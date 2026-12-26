    .text
    .globl trmv
    .type trmv, @function

/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 *   rdi = n
 *   rsi = L   (row-major n x n; only j <= i entries are used)
 *   rdx = x
 *   rcx = y
 *
 *   for i in 0..n-1:  y[i] = sum_{j=0..i} L[i*n+j] * x[j]
 *
 * Row i has exactly len = i+1 valid elements.  Every vector block is
 * issued only when the whole block lies inside those len elements, so
 * no garbage from the upper triangle is ever read.
 *
 * Registers: rax, rsi, rdi, rdx, rcx, r8, r9, r10, r11 (caller-saved)
 * and xmm0-xmm5.  No stack use, no calls.
 */
trmv:
    testq   %rdi, %rdi
    jle     .Ldone                  /* n <= 0 : nothing to do       */

    movq    %rdi, %r11
    shlq    $3, %r11                /* r11 = n*8 = row stride bytes */
    xorq    %r8, %r8                /* i = 0                        */

.Lrow:
    leaq    1(%r8), %r10            /* len = i+1   (preserved)      */
    vxorpd  %xmm1, %xmm1, %xmm1     /* acc0 = 0                     */
    vxorpd  %xmm2, %xmm2, %xmm2     /* acc1 = 0                     */
    xorq    %rax, %rax              /* j = 0                        */

    /* ---------------- 8 doubles per iteration ----------------
       enter/continue while  j + 8 <= len                          */
    movq    %r10, %r9
    subq    $8, %r9                 /* r9 = len - 8                 */
    js      .L8_done                /* len < 8                      */
.L8_loop:
    vmovupd (%rsi,%rax,8), %ymm3
    vmovupd 32(%rsi,%rax,8), %ymm4
    vmulpd  (%rdx,%rax,8), %ymm3, %ymm3
    vmulpd  32(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $8, %rax                /* j += 8                       */
    cmpq    %r9, %rax               /* j <= len-8 ?                 */
    jle     .L8_loop
.L8_done:
    vaddpd  %ymm2, %ymm1, %ymm1     /* fold the two accumulators    */

    /* ---------------- 4 doubles per iteration ----------------
       enter/continue while  j + 4 <= len                          */
    movq    %r10, %r9
    subq    $4, %r9                 /* r9 = len - 4                 */
    js      .L4_done                /* len < 4                      */
    cmpq    %r9, %rax               /* j <= len-4 ?                 */
    jg      .L4_done
.L4_loop:
    vmovupd (%rsi,%rax,8), %ymm3
    vmulpd  (%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $4, %rax                /* j += 4                       */
    cmpq    %r9, %rax
    jle     .L4_loop
.L4_done:

    /* ---------------- horizontal reduction ---------------- */
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm0     /* [a0+a2, a1+a3]               */
    vunpckhpd %xmm0, %xmm0, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0     /* scalar total                 */

    /* ---------------- scalar remainder (j < len) ---------------- */
    cmpq    %r10, %rax
    jge     .Lstore
.Ltail_loop:
    vmovsd  (%rsi,%rax,8), %xmm3
    vmulsd  (%rdx,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %r10, %rax
    jl      .Ltail_loop

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)     /* y[i]                         */

    addq    %r11, %rsi              /* rowp += n*8                  */
    addq    $1, %r8                 /* ++i                          */
    cmpq    %rdi, %r8
    jl      .Lrow

.Ldone:
    vzeroupper
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
