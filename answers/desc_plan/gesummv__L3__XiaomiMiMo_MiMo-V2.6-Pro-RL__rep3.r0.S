/* gesummv(n, alpha, beta, A, B, tmp, x, y)
 *
 * y[i] = alpha * (sum_j A[i][j]*x[j]) + beta * (sum_j B[i][j]*x[j])
 *
 * SysV AMD64 ABI argument registers:
 *   %rdi = n      %rsi = A     %rdx = B     %rcx = tmp
 *   %r8  = x      %r9  = y     %xmm0 = alpha   %xmm1 = beta   (FP-class args)
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        pushq   %rbx
        movq    %rdi, %rbx              /* rbx = n (constant)              */
        leaq    (,%rdi,8), %r10         /* r10 = 8*n  (row stride, bytes)  */
        movq    %rdi, %rax              /* rax = rows remaining            */

.Lrow:
        xorl    %r11d, %r11d            /* byte offset o inside row = 0    */
        vpxor   %ymm2, %ymm2, %ymm2     /* accA0 .. accA3                  */
        vpxor   %ymm3, %ymm3, %ymm3
        vpxor   %ymm4, %ymm4, %ymm4
        vpxor   %ymm5, %ymm5, %ymm5
        vpxor   %ymm6, %ymm6, %ymm6     /* accB0 .. accB3                  */
        vpxor   %ymm7, %ymm7, %ymm7
        vpxor   %ymm8, %ymm8, %ymm8
        vpxor   %ymm9, %ymm9, %ymm9

/* ---- Stage 1: 16 doubles (128 bytes) per iteration ------------------- */
        movq    %rbx, %rdi
        shrq    $4, %rdi                /* n16 = n >> 4                    */
        testq   %rdi, %rdi
        jz      .Lstage2

.Lstage1:
        /* element block 0 */
        vmovupd (%rsi,%r11), %ymm10
        vmovupd (%r8,%r11),  %ymm12
        vmulpd  %ymm12, %ymm10, %ymm10
        vaddpd  %ymm2, %ymm10, %ymm2
        vmovupd (%rdx,%r11), %ymm11
        vmulpd  %ymm12, %ymm11, %ymm11
        vaddpd  %ymm6, %ymm11, %ymm6

        /* element block 1 */
        vmovupd 32(%rsi,%r11), %ymm10
        vmovupd 32(%r8,%r11),  %ymm12
        vmulpd  %ymm12, %ymm10, %ymm10
        vaddpd  %ymm3, %ymm10, %ymm3
        vmovupd 32(%rdx,%r11), %ymm11
        vmulpd  %ymm12, %ymm11, %ymm11
        vaddpd  %ymm7, %ymm11, %ymm7

        /* element block 2 */
        vmovupd 64(%rsi,%r11), %ymm10
        vmovupd 64(%r8,%r11),  %ymm12
        vmulpd  %ymm12, %ymm10, %ymm10
        vaddpd  %ymm4, %ymm10, %ymm4
        vmovupd 64(%rdx,%r11), %ymm11
        vmulpd  %ymm12, %ymm11, %ymm11
        vaddpd  %ymm8, %ymm11, %ymm8

        /* element block 3 */
        vmovupd 96(%rsi,%r11), %ymm10
        vmovupd 96(%r8,%r11),  %ymm12
        vmulpd  %ymm12, %ymm10, %ymm10
        vaddpd  %ymm5, %ymm10, %ymm5
        vmovupd 96(%rdx,%r11), %ymm11
        vmulpd  %ymm12, %ymm11, %ymm11
        vaddpd  %ymm9, %ymm11, %ymm9

        addq    $128, %r11
        decq    %rdi
        jnz     .Lstage1

/* ---- Stage 2: leftover complete 4-double blocks (0..3 of them) ------- */
.Lstage2:
        movq    %rbx, %rdi
        shrq    $2, %rdi
        andl    $3, %edi                /* n4 = (n >> 2) & 3               */
        testq   %rdi, %rdi
        jz      .Lreduce

.Lstage2_loop:
        vmovupd (%rsi,%r11), %ymm10
        vmovupd (%r8,%r11),  %ymm12
        vmulpd  %ymm12, %ymm10, %ymm10
        vaddpd  %ymm2, %ymm10, %ymm2
        vmovupd (%rdx,%r11), %ymm11
        vmulpd  %ymm12, %ymm11, %ymm11
        vaddpd  %ymm6, %ymm11, %ymm6
        addq    $32, %r11
        decq    %rdi
        jnz     .Lstage2_loop

/* ---- Horizontal reduction: 8 accumulators -> xmm14 (tA), xmm15 (tB) - */
.Lreduce:
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm13
        vaddpd  %xmm13, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm13
        vaddsd  %xmm13, %xmm2, %xmm14  /* tA */

        vaddpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm9, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm6, %ymm6
        vextractf128 $1, %ymm6, %xmm13
        vaddpd  %xmm13, %xmm6, %xmm6
        vunpckhpd %xmm6, %xmm6, %xmm13
        vaddsd  %xmm13, %xmm6, %xmm15  /* tB */

/* ---- Stage 3: scalar tail, 0..3 elements ---------------------------- */
        movq    %rbx, %rdi
        andl    $3, %edi                /* r4 = n & 3                      */
        testq   %rdi, %rdi
        jz      .Lrow_end

.Ltail_loop:
        vmovsd  (%rsi,%r11), %xmm12
        vmovsd  (%r8,%r11),  %xmm13
        vmulsd  %xmm13, %xmm12, %xmm12
        vaddsd  %xmm12, %xmm14, %xmm14
        vmovsd  (%rdx,%r11), %xmm12
        vmulsd  %xmm13, %xmm12, %xmm12
        vaddsd  %xmm12, %xmm15, %xmm15
        addq    $8, %r11
        decq    %rdi
        jnz     .Ltail_loop

/* ---- Row epilogue: tmp[i] = tA, y[i] = alpha*tA + beta*tB ------------ */
.Lrow_end:
        vmovsd  %xmm14, (%rcx)          /* tmp[i] = tA (scratch, optional) */
        vmulsd  %xmm0, %xmm14, %xmm12   /* alpha * tA                      */
        vmulsd  %xmm1, %xmm15, %xmm13   /* beta  * tB                      */
        vaddsd  %xmm13, %xmm12, %xmm12
        vmovsd  %xmm12, (%r9)           /* y[i]                            */

        addq    %r10, %rsi              /* next row of A                   */
        addq    %r10, %rdx              /* next row of B                   */
        addq    $8, %rcx                /* tmp++                           */
        addq    $8, %r9                 /* y++                             */
        decq    %rax
        jnz     .Lrow

        vzeroupper
        popq    %rbx
        ret
        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
