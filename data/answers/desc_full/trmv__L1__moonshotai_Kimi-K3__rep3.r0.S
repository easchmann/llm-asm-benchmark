/* trmv: lower-triangular matrix-vector product
 *
 *   void trmv(long n, const double *L, const double *x, double *y)
 *
 *   y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
 *
 * System V AMD64: rdi = n, rsi = L, rdx = x, rcx = y
 * Uses AVX (4 doubles/vector, 2 accumulators, unrolled by 8).
 * Only caller-saved registers are used; no stack frame.
 */
    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    testq   %rdi, %rdi
    jle     .Lret
    xorl    %r8d, %r8d              # i = 0
    movq    %rsi, %r9               # r9 -> &L[i][0]
.Lrow:
    leaq    1(%r8), %r10            # len = i + 1
    movq    %r10, %rax
    andq    $-8, %rax               # bound for 2x4-wide unrolled loop
    xorl    %r11d, %r11d            # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator 0
    vxorpd  %ymm1, %ymm1, %ymm1     # accumulator 1
    jmp     .Lchk8
.Lloop8:                            # 8 elements per iteration
    vmovupd (%r9,%r11,8), %ymm2
    vmulpd  (%rdx,%r11,8), %ymm2, %ymm2
    vmovupd 32(%r9,%r11,8), %ymm3
    vmulpd  32(%rdx,%r11,8), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %r11
.Lchk8:
    cmpq    %rax, %r11
    jl      .Lloop8
    testq   $4, %r10                # one leftover 4-wide chunk?
    je      .Lreduce
    vmovupd (%r9,%r11,8), %ymm2
    vmulpd  (%rdx,%r11,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %r11
.Lreduce:                           # horizontal sum of ymm1+ymm0 -> xmm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Lchk1:                             # scalar tail: (len & 3) elements
    cmpq    %r10, %r11
    jge     .Lstore
    vmovsd  (%r9,%r11,8), %xmm2
    vmulsd  (%rdx,%r11,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %r11
    jmp     .Lchk1
.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)     # y[i] = result
    leaq    (%r9,%rdi,8), %r9       # advance to next row (r9 += n elements)
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lrow
    vzeroupper
.Lret:
    ret
    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
