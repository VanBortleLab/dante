#' Retrieve and combine GEO and SRA metadata
#'
#' Downloads metadata for a GEO series accession and combines information
#' from GEO and the NCBI Sequence Read Archive (SRA). The function identifies
#' the associated SRA study accession (SRP), retrieves SRA RunInfo metadata,
#' maps GEO samples (GSM) to SRA experiments (SRX) and sequencing runs (SRR),
#' and extracts basic GEO sample metadata and sample characteristics.
#'
#' @param gse_name A character string containing a GEO Series accession,
#'   such as `"GSE123456"`.
#'
#' @return A data frame containing combined GEO and SRA metadata. The returned
#'   data frame includes GSM, SRX, and SRR accessions, basic GEO sample
#'   metadata, sequencing run information, and parsed sample characteristics.
#'
#' @details
#' The function performs the following steps:
#'
#' \enumerate{
#'   \item Downloads the GEO Series using \code{GEOquery::getGEO()}.
#'   \item Identifies the associated SRA study (SRP) from the GEO metadata.
#'   \item Downloads SRA RunInfo metadata for the SRP accession.
#'   \item Extracts GSM sample accessions from the GEO Series.
#'   \item Retrieves basic sample metadata, including title, source name,
#'         and organism.
#'   \item Extracts sample characteristics using
#'         \code{\link{extract_characteristics}}().
#'   \item Maps GSM accessions to SRA experiment accessions (SRX).
#'   \item Combines the GEO and SRA information into a single data frame.
#' }
#'
#' @examples
#' \dontrun{
#' metadata <- get_complete_metadata("GSE123456")
#'
#' head(metadata)
#' }
#'
#' @export

get_complete_metadata <- function(gse_name){

  message("---------------------------------------")
  message("Downloading ", gse_name)                         # prints progress to the console

  ##########################################################
  ## Download GEO
  ##########################################################

  gse <- GEOquery::getGEO(gse_name, GSEMatrix = FALSE)      # getGEO downloads the series' SOFT file. 

  header   <- GEOquery::Meta(gse)                           # series-level metadata as a named list
  relation <- header$relation

  ##########################################################
  ## Get GSM IDs
  ##########################################################

  gsm_list <- GEOquery::GSMList(gse)                        # list of all sample (GSM) objects
  gsm_ids  <- names(gsm_list)

  ##########################################################
  ## Basic GSM metadata
  ##########################################################

  gsm_meta <- lapply(gsm_ids, function(id){                 # loop over every sample

    md <- GEOquery::Meta(gsm_list[[id]])

    data.frame(
      GSM         = id,
      title       = if (length(md$title) == 0) NA_character_ else md$title[1],
      source_name = if (length(md$source_name_ch1) == 0) NA_character_ else md$source_name_ch1[1],
      organism    = if (length(md$organism_ch1) == 0) NA_character_ else md$organism_ch1[1],
      stringsAsFactors = FALSE
    )
  })

  gsm_meta <- dplyr::bind_rows(gsm_meta)                     # stack the per-sample rows into one table
  ##########################################################
  ## Characteristics
  ##########################################################

  char_df <- lapply(gsm_ids, function(id){

    md  <- GEOquery::Meta(gsm_list[[id]])
    tmp <- extract_characteristics(md$characteristics_ch1)
    tmp$GSM <- id
    tmp
  })

  char_df <- dplyr::bind_rows(char_df)

  ##########################################################
  ## Extract SRX accession (one row per GSM)
  ##########################################################

  gsm_links <- lapply(gsm_ids, function(id){

    md  <- GEOquery::Meta(gsm_list[[id]])
    rel <- md$relation
    srx <- rel[grepl("SRX", rel)]

    srx <- if (length(srx) == 0) {
      NA_character_
    } else {
      sub(".*(SRX[0-9]+).*", "\\1", srx[1])
    }

    data.frame(GSM = id, SRX = srx, stringsAsFactors = FALSE)
  })

  gsm_links <- dplyr::bind_rows(gsm_links)

  ##########################################################
  ## Download RunInfo (SRP if available, otherwise per SRX)
  ##########################################################

  get_runinfo <- function(acc){
    url <- paste0(
      "https://trace.ncbi.nlm.nih.gov/Traces/sra-db-be/runinfo?acc=", acc
    )
    data.table::fread(url)
  }

  srp <- unique(sub(".*(SRP[0-9]+).*", "\\1",
                    relation[grepl("SRP", relation)]))

  if (length(srp) > 0) {

    message("SRP = ", paste(srp, collapse = ", "))
    runinfo <- dplyr::bind_rows(lapply(srp, get_runinfo))

  } else {

    message("No SRP found; falling back to per-SRX lookup")

    srx_ids <- stats::na.omit(unique(gsm_links$SRX))

    if (length(srx_ids) == 0)
      stop("No SRP or SRX accessions found for ", gse_name,
           ". The data may not be in SRA, or may not be released yet.")

    runinfo <- dplyr::bind_rows(lapply(srx_ids, get_runinfo))
  }

  ##########################################################
  ## Merge everything
  ##########################################################

  metadata <- runinfo %>%
    dplyr::rename(SRR = Run, SRX = Experiment) %>%
    dplyr::left_join(gsm_links, by = "SRX") %>%
    dplyr::left_join(gsm_meta,  by = "GSM") %>%
    dplyr::left_join(char_df,   by = "GSM")

  metadata
}
