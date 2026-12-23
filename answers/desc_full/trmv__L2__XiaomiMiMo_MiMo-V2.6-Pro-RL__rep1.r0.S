/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * y = L * x   with L lower triangular (row-major, only j <= i part is valid).
 *
 * System V AMD64: rdi = n, rsi = L, rdx = x, rcx = y
 */

        .text
        .globl  trmv
        .type   trmv, @function
        .p2align 4
trmv:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13

        movq    %rdi, %rbx              /* rbx = n                       */
        movq    %rsi, %rbp              /* rbp = L, start of current row */
        movq    %rdx, %r12              /* r12 = x                       */
        movq    %rcx, %r13              /* r13 = y                       */
        movl    $1, %r11d               /* r11 = k = i+1 (row length)    */

        .p2align 4
.Lrow:
        cmpq    $8, %r11                /* short rows -> scalar path     */
        jb      .Lsmall

        /* ---- 8 - wide blocks --------------------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator 0                 */
        vxorpd  %ymm1, %ymm1, %ymm1     /* accumulator 1                 */
        xorl    %esi, %esi              /* j = 0                         */
        movq    %r11, %r8
        andq    $-8, %r9 /* dummy */     /* unused placeholder removed    */
        movq    %r8, %r9
        andq    $-8, %r9                /* r9 = k & ~7 (end of 8-blocks) */

        .p2align 4
.Lvec8:
        vmovupd (%rbp,%rsi,8),    %ymm2 /* L[i][j     .. j+3]            */
        vmovupd 32(%rbp,%rsi,8),  %ymm3 /* L[i][j+4   .. j+7]            */
        vmulpd  (%r12,%rsi,8),    %ymm2, %ymm2 /* x[j  .. j+3]          */
        vmulpd  32(%r12,%rsi,8),  %ymm3, %ymm3 /* x[j+4.. j+7]          */
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $8, %rsi
        cmpq    %r9, %rsi
        jb      .Lvec8

        /* ---- possibly one 4 - wide block --------------------------- */
        subq    %rsi, %r8               /* r8 = remaining elements       */
        cmpq    $4, %r8
        jb      .Lscalar
        vmovupd (%rbp,%rsi,8),  %ymm2
        vmulpd  (%r12,%rsi,8),  %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $4, %rsi
        subq    $4, %r8

        /* ---- 0 .. 3 elements left ---------------------------------- */
.Lscalar:
        vxorpd  %xmm5, %xmm5, %xmm5     /* scalar tail sum               */
        testq   %r8, %r8
        jz      .Lreduce
.Lsloop:
        vmovsd  (%rbp,%rsi,8),  %xmm4
        vmulsd  (%r12,%rsi,8),  %xmm4, %xmm4
        vaddsd  %xmm4, %xmm5, %xmm5
        addq    $1, %rsi
        subq    $1, %r8
        jnz     .Lsloop

        /* ---- horizontal reduction and store ------------------------ */
.Lreduce:
        vaddpd       %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd       %xmm1, %xmm0, %xmm0
        vhaddpd      %xmm0, %xmm0, %xmm0
        vaddsd       %xmm5, %xmm0, %xmm0
        vmovsd       %xmm0, (%r13)
        jmp          .Lnext

        .p2align 4
.Lsmall:                        /* 1.. 7 elements: plain scalar sum      */
        vxorpd  %xmm5, %xmm5, %xmm5
        xorl    %esi, %esi
.Lsmall_loop:
        vmovsd  (%rbp,%rsi,8),  %xmm4
        vmulsd  (%r12,%rsi,8),  %xmm4, %xmm4
        vaddsd  %xmm4, %xmm5, %xmm5
        addq    $1, %rsi
        cmpq    %r11, %rsi
        jb      .Lsmall_loop
        vmovsd  %xmm5, (%r13)

        /* ---- advance to the next row ------------------------------- */
.Lnext:
        leaq    (%rbp,%rbx,8), %rbp     /* pL += n doubles               */
        addq    $8, %r13                /* next output element           */
        incq    %r11                    /* k = i + 1 for the next row    */
        cmpq    %rbx, %r11              /* while (k <= n)                */
        jle     .Lrow

        vzeroupper
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
