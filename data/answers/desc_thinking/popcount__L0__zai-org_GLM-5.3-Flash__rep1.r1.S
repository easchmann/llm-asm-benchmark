# void popcount(long n, const unsigned long *a, long *counts)
# Computes the population count (number of set bits) of each 64-bit
# element of a[] and stores the result in counts[].
#
# Strategy:
#   - Process 4 elements at a time with AVX2 using the nibble-lookup
#     (vpshufb) byte popcount trick, then vpsadbw to horizontally sum
#     the 8 byte-popcounts of each 64-bit lane.
#   - Handle the remainder (n % 4 elements) scalar with v &= v - 1.

    .text
    .globl popcount
    .type popcount, @function
popcount:
    # rdi = n, rsi = a, rdx = counts

    mov     %rdi, %rcx
    and     $-4, %rcx           # rcx = number of elements processed in groups of 4 (n & ~3)
    jz      .Ltail              # no full group of 4 -> straight to scalar tail

    # Load AVX2 constants
    lea     .Lmask0f(%rip), %rax
    vmovdqu (%rax), %ymm5       # ymm5 = 0x0f repeated (nibble mask)
    lea     .Lnibpop(%rip), %rax
    vmovdqu (%rax), %ymm4       # ymm4 = popcount table for 4-bit nibbles (both lanes)

    xor     %r9d, %r9d          # r9 = i (element index)
.Lvloop:
    vmovdqu (%rsi,%r9,8), %ymm0 # load 4 qwords (32 bytes)

    vpsrlw  $4, %ymm0, %ymm2    # high nibbles (bits 4..7 of each byte)
    vpand   %ymm5, %ymm0, %ymm1 # low nibbles
    vpand   %ymm5, %ymm2, %ymm2 # mask high nibbles

    vpshufb %ymm1, %ymm4, %ymm1 # popcount of low nibbles
    vpshufb %ymm2, %ymm4, %ymm2 # popcount of high nibbles

    vpaddb  %ymm2, %ymm1, %ymm1 # per-byte popcount of each byte

    vpxor   %ymm2, %ymm2, %ymm2
    vpsadbw %ymm2, %ymm1, %ymm1 # sum 8 byte-popcounts of each 64-bit lane
                                # result: popcount in low 16 bits of each qword,
                                # upper bits zero -> valid longs

    vmovdqu %ymm1, (%rdx,%r9,8) # store 4 counts

    add     $4, %r9
    cmp     %rcx, %r9
    jb      .Lvloop

.Ltail:
    mov     %rcx, %r9           # r9 = i = n & ~3 (start of remainder)
.Ltloop:
    cmp     %rdi, %r9
    jae     .Ldone
    mov     (%rsi,%r9,8), %rax  # v = a[i]
    xor     %r10d, %r10d        # c = 0
.Lpop:
    test    %rax, %rax
    jz      .Lstore
    lea     -1(%rax), %r11      # v - 1
    and     %r11, %rax          # v &= v - 1
    inc     %r10                # c++
    jmp     .Lpop
.Lstore:
    mov     %r10, (%rdx,%r9,8)  # counts[i] = c
    inc     %r9
    jmp     .Ltloop

.Ldone:
    vzeroupper
    ret
.Lendpopcount:
    .size popcount, .Lendpopcount - popcount

    .section .rodata
    .balign 32
.Lnibpop:
    # popcount of each 4-bit nibble, duplicated for the second 128-bit lane
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
.Lmask0f:
    .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
