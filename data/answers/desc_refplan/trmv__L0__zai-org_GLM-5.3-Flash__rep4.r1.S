# void trmv(long n, const double *L, const double *x, double *y)
#
# Computes y[i] = sum_{j=0}^{i} L[i*n + j] * x[j], using only the lower
# triangle (j <= i) of the row-major matrix L. Entries above the diagonal
# of L are never read.
#
# GNU assembler, AT&T syntax, System V x86-64.

    .text
    .globl trmv
    .type   trmv, @function
trmv:
    # Arguments: n = %rdi, L = %rsi, x = %rdx, y = %rcx
    # Row index i = %r8, column index j = %r9,
    # %r10 = i + 1 (number of valid columns in this row),
    # %r11 = (i + 1) & -4  (count of columns handled by the vector loop),
    # %rsi walks the rows of L (advanced by 8*n per row), %rcx walks y.
    # %ymm0 accumulates, %ymm1/%xmm1/%xmm2 are temporaries.

    xorl    %r8d, %r8d              # i = 0

.Lrow_loop:
    cmpq    %rdi, %r8               # i < n ?
    jae     .Ldone

    leaq    1(%r8), %r10            # r10 = i + 1 (valid columns: 0..i)
    movq    %r10, %r11
    andq    $-4, %r11               # r11 = largest multiple of 4 <= i+1

    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator = 0
    xorl    %r9d, %r9d              # j = 0

.Lvec_loop:
    cmpq    %r11, %r9               # j < vector bound ?
    jae     .Lvec_end
    vmovupd (%rsi,%r9,8), %ymm1     # L[i*n + j .. j+3]
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1   # * x[j .. j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    jmp     .Lvec_loop

.Lvec_end:
    # Horizontal reduction of the four-lane accumulator.
    vextractf128 $0x1, %ymm0, %xmm1  # high 128 bits: [p2, p3]
    vaddpd  %xmm1, %xmm0, %xmm0     # lanes: [p0+p2, p1+p3]
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 = p1+p3
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0 = (p0+p2) + (p1+p3) = total

.Lscal_loop:
    cmpq    %r10, %r9               # j <= i ?
    jae     .Lstore
    vmovsd  (%rdx,%r9,8), %xmm2     # x[j]
    vmulsd  (%rsi,%r9,8), %xmm2, %xmm1   # * L[i*n + j]
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .Lscal_loop

.Lstore:
    vmovsd  %xmm0, (%rcx)           # y[i] = sum
    addq    $8, %rcx                # advance y pointer
    leaq    (%rsi,%rdi,8), %rsi     # advance L row pointer by 8*n bytes
    incq    %r8                     # i++
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size   trmv, .-trmv
