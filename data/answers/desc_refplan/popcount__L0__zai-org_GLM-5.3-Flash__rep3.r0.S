# void popcount(long n, const unsigned long *a, long *counts)
# System V AMD64: n in %rdi, a in %rsi, counts in %rdx

    .text
    .globl popcount
    .type  popcount, @function
popcount:
    movabsq $0x5555555555555555, %r8        # 01 mask
    movabsq $0x3333333333333333, %r9        # 0011 mask
    movabsq $0x0F0F0F0F0F0F0F0F, %r10       # 00001111 mask
    movabsq $0x0101010101010101, %r11       # multiplier
.Lloop:
    movq    (%rsi), %rax                    # v = a[i]
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx                       # (v >> 1) & 0x55...
    subq    %rcx, %rax                      # v = v - ((v>>1) & 0x55...)  2-bit counts
    movq    %rax, %rcx
    andq    %r9, %rax                       # low part masked
    shrq    $2, %rcx
    andq    %r9, %rcx                       # (v >> 2) & 0x33...
    addq    %rcx, %rax                      # v = 4-bit counts
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax                      # v = v + (v >> 4)
    andq    %r10, %rax                      # v = 8-bit byte counts
    imulq   %r11, %rax                      # v *= 0x0101... (sum bytes)
    shrq    $56, %rax                       # top byte = total popcount
    movq    %rax, (%rdx)                    # counts[i] = c
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop
    ret
    .size  popcount, .-popcount
