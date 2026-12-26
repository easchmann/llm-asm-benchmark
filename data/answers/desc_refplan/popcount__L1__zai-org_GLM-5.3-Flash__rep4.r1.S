# void popcount(long n, const unsigned long *a, long *counts)
# System V AMD64: n -> rdi, a -> rsi, counts -> rdx
# Computes the popcount of each 64-bit element of a into counts,
# using the classic shift-and-mask (SWAR) method in GPRs.

.text
.globl popcount
popcount:
    movabsq $0x5555555555555555, %r8    # mask for pairs of bits
    movabsq $0x3333333333333333, %r9    # mask for nibbles
    movabsq $0x0f0f0f0f0f0f0f0f, %r10   # mask for bytes
    movabsq $0x0101010101010101, %r11   # multiplier to sum bytes

.Lloop:
    movq  (%rsi), %rax                  # rax = a[i]

    # rax = rax - ((rax >> 1) & 0x5555...)  -> 2-bit counts
    movq  %rax, %rcx
    shrq  $1, %rcx                      # logical shift: counts the top bit too
    andq  %r8, %rcx
    subq  %rcx, %rax

    # rax = (rax & 0x3333...) + ((rax >> 2) & 0x3333...)  -> 4-bit counts
    movq  %rax, %rcx
    shrq  $2, %rcx                      # shift the ORIGINAL value
    andq  %r9, %rcx
    andq  %r9, %rax
    addq  %rcx, %rax

    # rax = (rax + (rax >> 4)) & 0x0f0f...  -> 8-bit counts
    movq  %rax, %rcx
    shrq  $4, %rcx
    addq  %rax, %rcx
    andq  %r10, %rcx

    # rcx = (rcx * 0x0101...) >> 56  -> byte 7 holds the total popcount (0..64)
    imulq %r11, %rcx
    shrq  $56, %rcx

    movq  %rcx, (%rdx)                  # counts[i] = popcount

    addq  $8, %rsi
    addq  $8, %rdx
    decq  %rdi
    jne   .Lloop

    ret
