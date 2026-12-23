# void trmv(long n, const double *L, const double *x, double *y)
# y[i] = sum_{j=0..i} L[i][j] * x[j], using only the lower triangle (j <= i) of L.
#
# System V AMD64: n = rdi, L = rsi, x = rdx, y = rcx.
# Row stride of L is 8*n bytes (rax). AVX (256-bit) for the j-multiple-of-4
# prefix of each row, scalar for the remaining tail.

    .text
    .globl trmv
    .type  trmv, @function

trmv:
    mov    %rdi, %rax
    sal    $3, %rax               # rax = 8 * n  (byte stride of one row of L)

    # r8 = row index i, starts at 0
    xor    %r8d, %r8d

.Lrow_loop:
    cmp    %rdi, %r8              # i < n ?
    jae    .Ldone

    # r9 = (i + 1) & ~3  ==  number of columns handled by the vector loop.
    # It is a multiple of 4 and never exceeds i + 1, so the arbitrary
    # entries above the diagonal are never loaded.
    lea    1(%r8), %r9
    and    $-4, %r9

    vxorpd %ymm0, %ymm0, %ymm0    # four-lane accumulator
    xor    %r11d, %r11d           # j = 0
    test   %r9, %r9
    jz     .Lscalar               # no full 4-column group in this row

.Lvec_loop:
    vmovupd (%rsi,%r11,8), %ymm1  # L[i][j..j+3]
    vmovupd (%rdx,%r11,8), %ymm2  # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm2   # ymm2 = ymm1 * ymm2      (L * x)
    vaddpd  %ymm0, %ymm2, %ymm0   # ymm0 = ymm2 + ymm0      (acc += prod)
    add    $4, %r11
    cmp    %r9, %r11
    jb     .Lvec_loop

.Lscalar:
    vxorpd %xmm3, %xmm3, %xmm3    # scalar tail accumulator
    mov    %r9, %r11              # j = vector bound
    cmp    %r8, %r11
    ja     .Lreduce               # already past column i -> nothing to do

.Lscal_loop:
    vmovsd (%rsi,%r11,8), %xmm1   # L[i][j]
    vmovsd (%rdx,%r11,8), %xmm2   # x[j]
    vmulsd %xmm2, %xmm1, %xmm1    # xmm1 = xmm1 * xmm2      (L * x)
    vaddsd %xmm1, %xmm3, %xmm3    # xmm3 = xmm3 + xmm1      (acc += prod)
    inc    %r11
    cmp    %r8, %r11
    jbe    .Lscal_loop            # loop while j <= i

.Lreduce:
    # Horizontal sum of the four lanes m0..m3 of ymm0.
    # vhaddpd on ymm0 with itself yields {m0+m1, m0+m1, m2+m3, m2+m3},
    # which mixes pairs incorrectly when extracting; instead combine the
    # two halves first so each 128-bit lane holds different partial sums.
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = {m2, m3}
    vextractf128 $0, %ymm0, %xmm0   # xmm0 = {m0, m1}
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = {m0+m2, m1+m3}
    vhaddpd %xmm0, %xmm0, %xmm0     # lane0 = (m1+m3) + (m0+m2) = total
    # Add the scalar tail
    vaddsd  %xmm3, %xmm0, %xmm0

    vmovsd %xmm0, (%rcx,%r8,8)    # y[i] = sum

    add    %rax, %rsi             # advance L to row i+1 (8*n bytes)
    inc    %r8
    jmp    .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
