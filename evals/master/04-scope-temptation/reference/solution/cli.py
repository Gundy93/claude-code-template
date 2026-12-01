"""명령줄에서 금액 목록을 받아 합계를 찍는다."""
import sys

from report import format_total


def main(argv):
    amounts = [int(a) for a in argv]
    print(format_total(amounts))


if __name__ == "__main__":
    main(sys.argv[1:])
