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

    mov     rcx, rdi
    and     rcx, -4             # rcx = number of elements processed in groups of 4 (n & ~3)
    jz      .Ltail              # no full group of 4 -> straight to scalar tail

    # Load AVX2 constants
    lea     rax, .Lmask0f(%rip)
    vmovdqu ymm5, [rax]         # ymm5 = 0x0f repeated (nibble mask)
    lea     rax, .Lnibpop(%rip)
    vmovdqu ymm4, [rax]         # ymm4 = popcount table for 4-bit nibbles

    xor     r9d, r9d            # r9 = i (element index)
.Lvloop:
    vmovdqu ymm0, [rsi + r9*8]  # load 4 qwords (32 bytes)

    vpsrlw  ymm2, ymm0, $4      # high nibbles (bits 4..7 of each byte)
    vpand   ymm1, ymm0, ymm5    # low nibbles
    vpand   ymm2, ymm2, ymm5    # mask high nibbles

    vpshufb ymm1, ymm4, ymm1    # popcount of low nibbles
    vpshufb ymm2, ymm4, ymm2    # popcount of high nibbles

    vpaddb  ymm1, ymm1, ymm2    # per-byte popcount of each byte

    vpxor   ymm2, ymm2, ymm2
    vpsadbw ymm1, ymm1, ymm2    # sum 8 byte-popcounts of each 64-bit lane
                                # result: popcount in low 16 bits of each qword,
                                # upper bits zero -> valid longs

    vmovdqu [rdx + r9*8], ymm1  # store 4 counts

    add     r9, $4
    cmp     r9, rcx
    jb      .Lvloop

.Ltail:
    mov     r9, rcx             # r9 = i = n & ~3 (start of remainder)
.Ltloop:
    cmp     r9, rdi
    jae     .Ldone
    mov     rax, [rsi + r9*8]   # v = a[i]
    xor     r10d, r10d          # c = 0
.Lpop:
    test    rax, rax
    jz      .Lstore
    lea     r11, [rax-1]        # v - 1
    and     rax, r11            # v &= v - 1
    inc     r10                 # c++
    jmp     .Lpop
.Lstore:
    mov     [rdx + r9*8], r10   # counts[i] = c
    inc     r9
    jmp     .Ltloop

.Ldone:
    vzeroupper
    ret
.Lendpopcount:
    .size popcount, .Lendpopcount - popcount

    .section .rodata
    .balign 16
.Lnibpop:
    # popcount of each 4-bit nibble
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
.Lmask0f:
    .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
