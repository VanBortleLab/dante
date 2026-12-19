#' Extract sample characteristics into separate columns
#'
#' Parses a character vector containing sample characteristics in
#' `"key: value"` format and converts the characteristics into a
#' one-row data frame. Each characteristic key becomes a column name
#' and its corresponding value becomes the column value.
#'
#' @param x A character vector containing sample characteristics in
#'   `"key: value"` format.
#'
#' @return A data frame containing the extracted characteristics as
#'   separate columns. Returns an empty data frame if \code{x} is empty
#'   or contains only missing values.
#'
#' @examples
#' \dontrun{
#' characteristics <- c(
#'   "cell type: HeLa",
#'   "treatment: control",
#'   "time: 24 hours"
#' )
#'
#' extract_characteristics(characteristics)
#' }
#'
#' @export


extract_characteristics <- function(x){

  x <- trimws(unlist(x))
  x <- x[!is.na(x) & nzchar(x)]

  # one empty row, so tmp$GSM <- id still works
  if(length(x) == 0)
    return(data.frame(row.names = 1))

  has_sep <- grepl(": ", x, fixed = TRUE)

  keys <- ifelse(has_sep,
                 sub(": .*$", "", x, perl = TRUE),          # text before first ": "
                 paste0("characteristic_", seq_along(x)))

  values <- ifelse(has_sep,
                   sub("^.*?: ", "", x, perl = TRUE),       # text after first ": "
                   x)

  keys <- make.names(keys, unique = TRUE)

  as.data.frame(as.list(setNames(values, keys)),
                stringsAsFactors = FALSE,
                check.names = FALSE)
}
