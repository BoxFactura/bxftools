import argparse
import os
import sys

import pyzipper


def bxfzip(zip_filename, source_folder=None, delete=(), last=None, debug=False):
    # careful=True (the fork's default in append mode) rewrites the whole central
    # directory after every file. insecure_delete=True skips compaction: deleting
    # the last entry truncates the archive, any other entry is only dropped from
    # the directory.
    with pyzipper.AESZipFile(zip_filename, 'a', compression=pyzipper.ZIP_DEFLATED, insecure_delete=True) as zip_file:
        zip_file.careful = False
        for name in delete:
            delete_entry(zip_file, name, debug)
        if source_folder:
            add_folder(zip_file, source_folder)
        if last:
            source, arcname = last
            zip_file.write(source, arcname)
            if debug:
                print(f"Appended '{source}' as '{arcname}' at the end of '{zip_filename}'")


def delete_entry(zip_file, name, debug):
    try:
        zip_file.delete(name)
    except KeyError:
        print(f"'{name}' is not in the archive, nothing to delete", file=sys.stderr)
        return
    if debug:
        print(f"Deleted '{name}'")


def add_folder(zip_file, source_folder):
    for root, _, files in os.walk(source_folder):
        for file in files:
            full_path = os.path.join(root, file)
            zip_file.write(full_path, os.path.relpath(full_path, source_folder))


def main():
    parser = argparse.ArgumentParser(
        description="Append a folder to a zip archive. Deletions run first, then the folder is added, "
                    "then --last is appended so that entry stays at the end of the archive.")
    parser.add_argument('-z', '--zip', required=True, help='Destination zip file path')
    parser.add_argument('-p', '--path', help='Source folder whose contents are added to the archive')
    parser.add_argument('-d', '--delete', nargs='+', default=[], metavar='NAME',
                        help='Entries to delete before adding. Deleting the last entry truncates the archive; '
                             'any other entry is only dropped from the central directory')
    parser.add_argument('--last', nargs=2, metavar=('FILE', 'ARCNAME'),
                        help='File to append as the final entry of the archive, stored as ARCNAME')
    parser.add_argument('--debug', action='store_true', help='Enable debug output')
    args = parser.parse_args()

    if not (args.path or args.delete or args.last):
        parser.error('at least one of --path, --delete or --last is required')

    if args.path and not os.path.isdir(args.path):
        print(f"Error: The provided folder path '{args.path}' does not exist or is not a directory.", file=sys.stderr)
        sys.exit(1)

    if args.delete and not os.path.exists(args.zip):
        print(f"Error: The zip file '{args.zip}' does not exist.", file=sys.stderr)
        sys.exit(1)

    try:
        bxfzip(args.zip, source_folder=args.path, delete=args.delete, last=args.last, debug=args.debug)
    except Exception as e:
        print(f"An error occurred: {e}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
