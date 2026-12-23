    .text
    .globl trmv
    .type trmv, @function

/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 *   rdi = n
 *   rsi = L   (row-major, n x n, lower triangle + diagonal used)
 *   rdx = x
 *   rcx = y
 *
 *   for i in 0..n-1:  y[i] = sum_{j=0..i} L[i*n+j] * x[j]
 *
 * Registers used: rax, rsi, rdi, rdx, rcx, r8, r9, r10, r11 (all
 * caller-saved or arguments) and xmm0-xmm5.  No stack use, no calls.
 */
trmv:
    testq   %rdi, %rdi
    jle     .Ldone                  /* n <= 0 : nothing to do */

    xorq    %r8, %r8                /* i = 0 */
    xorq    %r9, %r9                /* roff = i*n, in elements */

.Lrow:
    leaq    (%rsi,%r9,8), %r11      /* rowp = L + i*n */
    leaq    1(%r8), %r10            /* len  = i+1 */

    vxorpd  %xmm1, %xmm1, %xmm1     /* ymm1 accumulator = 0 */
    vxorpd  %xmm2, %xmm2, %xmm2     /* ymm2 accumulator = 0 */
    xorq    %rax, %rax              /* j = 0 */

    /* ---------------- 8 doubles per iteration ---------------- */
    subq    $8, %r10                /* r10 = len - 8 */
    js      .L8_done                /* len < 8 */
.L8_loop:
    vmovupd (%r11,%rax,8), %ymm3
    vmovupd 32(%r11,%rax,8), %ymm4
    vmulpd  (%rdx,%rax,8), %ymm3, %ymm3
    vmulpd  32(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $8, %rax
    cmpq    %r10, %rax
    jle     .L8_loop
.L8_done:
    addq    $8, %r10                /* restore r10 = len */

    vaddpd  %ymm2, %ymm1, %ymm1

    /* ---------------- 4 doubles per iteration ---------------- */
    subq    $4, %r10                /* r10 = len - 4 */
    js      .L4_done
.L4_loop:
    vmovupd (%r11,%rax,8), %ymm3
    vmulpd  (%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $4, %rax
    cmpq    %r10, %rax
    jle     .L4_loop
.L4_done:
    addq    $4, %r10                /* restore r10 = len */

    /* ---------------- horizontal reduction ---------------- */
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm0     /* xmm0 = [a0+a2, a1+a3] */
    vunpckhpd %xmm0, %xmm0, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0     /* xmm0 = total */

    /* ---------------- scalar remainder ---------------- */
    cmpq    %r10, %rax
    jge     .Lstore
.Ltail_loop:
    vmovsd  (%r11,%rax,8), %xmm3
    vmulsd  (%rdx,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %r10, %rax
    jl      .Ltail_loop

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)

    addq    %rdi, %r9               /* roff += n */
    addq    $1, %r8                 /* ++i */
    cmpq    %rdi, %r8
    jl      .Lrow

.Ldone:
    vzeroupper
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
