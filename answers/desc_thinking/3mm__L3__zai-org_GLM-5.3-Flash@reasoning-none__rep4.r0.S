/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G);
 *
 * Computes G = (A*B) * (C*D):
 *   E (ni x nj) = A (ni x nk) * B (nk x nj)
 *   F (nj x nl) = C (nj x nm) * D (nm x nl)
 *   G (ni x nl) = E (ni x nj) * F (nj x nl)
 *
 * Every product is evaluated row by row: for each output row i the row is
 * zeroed, and then for every contraction index k the whole row k of the
 * right hand operand, scaled by the scalar element, is accumulated into it
 * (an axpy over the row).  The row axpy processes 4 doubles per iteration
 * with AVX; up to 3 remaining elements per row are handled scalar.
 */

        .text
        .p2align 4
        .globl  mm3
        .type   mm3, @function
mm3:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $96, %rsp

        /* save scalar arguments; stack args begin at 16(%rbp) */
        mov     %rdi, 0(%rsp)           /* ni */
        mov     %rsi, 8(%rsp)           /* nj */
        mov     %rdx, 16(%rsp)          /* nk */
        mov     %rcx, 24(%rsp)          /* nl */
        mov     %r8, 32(%rsp)           /* nm */
        mov     %r9, 40(%rsp)           /* E  */
        mov     16(%rbp), %rax
        mov     %rax, 48(%rsp)          /* A  */
        mov     24(%rbp), %rax
        mov     %rax, 56(%rsp)          /* B  */
        mov     32(%rbp), %rax
        mov     %rax, 64(%rsp)          /* F  */
        mov     40(%rbp), %rax
        mov     %rax, 72(%rsp)          /* C  */
        mov     48(%rbp), %rax
        mov     %rax, 80(%rsp)          /* D  */
        mov     56(%rbp), %rax
        mov     %rax, 88(%rsp)          /* G  */

/*
 * phase 1: E = A * B   (rows ni, columns nj, contraction nk)
 */
        mov     0(%rsp), %r8            /* number of rows (ni)        */
        mov     16(%rsp), %r9           /* contraction length (nk)    */
        mov     8(%rsp), %rax
        shl     $3, %rax
        mov     %rax, %r11              /* dst row stride bytes nj*8  */
        mov     16(%rsp), %rax
        shl     $3, %rax
        mov     %rax, %rdi              /* src row stride bytes nk*8  */
        mov     40(%rsp), %rbx          /* E                          */
        mov     48(%rsp), %r15          /* A                          */
.L1row:
        lea     (%rbx, %r11), %r14      /* end of current dst row     */
        mov     %r11, %rcx
        and     $-32, %rcx
        add     %rbx, %rcx              /* end of full 32 byte blocks */
        vxorpd  %ymm4, %ymm4, %ymm4
        mov     %rbx, %rax
.L1z4:
        cmp     %rcx, %rax
        jae     .L1zt
        vmovupd %ymm4, (%rax)
        add     $32, %rax
        jmp     .L1z4
.L1zt:
        cmp     %r14, %rax
        jae     .L1zd
        vmovsd  %xmm4, (%rax)
        add     $8, %rax
        jmp     .L1zt
.L1zd:
        mov     %r11, %rsi
        and     $-32, %rsi
        add     %rbx, %rsi              /* full block boundary        */
        mov     56(%rsp), %r13          /* B                          */
        mov     %r15, %r12              /* scalar pointer in src row  */
        mov     %r9, %r10               /* k counter                  */
.L1k:
        vbroadcastsd (%r12), %ymm0
        vmovsd  (%r12), %xmm0
        mov     %rbx, %rax
        mov     %r13, %rdx
        cmp     %rsi, %rax
        je      .L1mt
.L1in:
        vmulpd  (%rdx), %ymm0, %ymm2
        vaddpd  (%rax), %ymm2, %ymm2
        vmovupd %ymm2, (%rax)
        add     $32, %rax
        add     $32, %rdx
        cmp     %rsi, %rax
        jb      .L1in
.L1mt:
        cmp     %r14, %rax
        jae     .L1kd
        vmovsd  (%rdx), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%rax), %xmm1, %xmm1
        vmovsd  %xmm1, (%rax)
        add     $8, %rax
        add     $8, %rdx
        jmp     .L1mt
.L1kd:
        add     $8, %r12
        add     %r11, %r13
        dec     %r10
        jnz     .L1k
        add     %r11, %rbx
        add     %rdi, %r15
        dec     %r8
        jnz     .L1row

/*
 * phase 2: F = C * D   (rows nj, columns nl, contraction nm)
 */
        mov     8(%rsp), %r8            /* number of rows (nj)        */
        mov     32(%rsp), %r9           /* contraction length (nm)    */
        mov     24(%rsp), %rax
        shl     $3, %rax
        mov     %rax, %r11              /* dst row stride bytes nl*8  */
        mov     32(%rsp), %rax
        shl     $3, %rax
        mov     %rax, %rdi              /* src row stride bytes nm*8  */
        mov     64(%rsp), %rbx          /* F                          */
        mov     72(%rsp), %r15          /* C                          */
.L2row:
        lea     (%rbx, %r11), %r14      /* end of current dst row     */
        mov     %r11, %rcx
        and     $-32, %rcx
        add     %rbx, %rcx              /* end of full 32 byte blocks */
        vxorpd  %ymm4, %ymm4, %ymm4
        mov     %rbx, %rax
.L2z4:
        cmp     %rcx, %rax
        jae     .L2zt
        vmovupd %ymm4, (%rax)
        add     $32, %rax
        jmp     .L2z4
.L2zt:
        cmp     %r14, %rax
        jae     .L2zd
        vmovsd  %xmm4, (%rax)
        add     $8, %rax
        jmp     .L2zt
.L2zd:
        mov     %r11, %rsi
        and     $-32, %rsi
        add     %rbx, %rsi              /* full block boundary        */
        mov     80(%rsp), %r13          /* D                          */
        mov     %r15, %r12              /* scalar pointer in src row  */
        mov     %r9, %r10               /* k counter                  */
.L2k:
        vbroadcastsd (%r12), %ymm0
        vmovsd  (%r12), %xmm0
        mov     %rbx, %rax
        mov     %r13, %rdx
        cmp     %rsi, %rax
        je      .L2mt
.L2in:
        vmulpd  (%rdx), %ymm0, %ymm2
        vaddpd  (%rax), %ymm2, %ymm2
        vmovupd %ymm2, (%rax)
        add     $32, %rax
        add     $32, %rdx
        cmp     %rsi, %rax
        jb      .L2in
.L2mt:
        cmp     %r14, %rax
        jae     .L2kd
        vmovsd  (%rdx), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%rax), %xmm1, %xmm1
        vmovsd  %xmm1, (%rax)
        add     $8, %rax
        add     $8, %rdx
        jmp     .L2mt
.L2kd:
        add     $8, %r12
        add     %r11, %r13
        dec     %r10
        jnz     .L2k
        add     %r11, %rbx
        add     %rdi, %r15
        dec     %r8
        jnz     .L2row

/*
 * phase 3: G = E * F   (rows ni, columns nl, contraction nj)
 */
        mov     0(%rsp), %r8            /* number of rows (ni)        */
        mov     8(%rsp), %r9            /* contraction length (nj)    */
        mov     24(%rsp), %rax
        shl     $3, %rax
        mov     %rax, %r11              /* dst row stride bytes nl*8  */
        mov     8(%rsp), %rax
        shl     $3, %rax
        mov     %rax, %rdi              /* src row stride bytes nj*8  */
        mov     88(%rsp), %rbx          /* G                          */
        mov     40(%rsp), %r15          /* E                          */
.L3row:
        lea     (%rbx, %r11), %r14      /* end of current dst row     */
        mov     %r11, %rcx
        and     $-32, %rcx
        add     %rbx, %rcx              /* end of full 32 byte blocks */
        vxorpd  %ymm4, %ymm4, %ymm4
        mov     %rbx, %rax
.L3z4:
        cmp     %rcx, %rax
        jae     .L3zt
        vmovupd %ymm4, (%rax)
        add     $32, %rax
        jmp     .L3z4
.L3zt:
        cmp     %r14, %rax
        jae     .L3zd
        vmovsd  %xmm4, (%rax)
        add     $8, %rax
        jmp     .L3zt
.L3zd:
        mov     %r11, %rsi
        and     $-32, %rsi
        add     %rbx, %rsi              /* full block boundary        */
        mov     64(%rsp), %r13          /* F                          */
        mov     %r15, %r12              /* scalar pointer in src row  */
        mov     %r9, %r10               /* k counter                  */
.L3k:
        vbroadcastsd (%r12), %ymm0
        vmovsd  (%r12), %xmm0
        mov     %rbx, %rax
        mov     %r13, %rdx
        cmp     %rsi, %rax
        je      .L3mt
.L3in:
        vmulpd  (%rdx), %ymm0, %ymm2
        vaddpd  (%rax), %ymm2, %ymm2
        vmovupd %ymm2, (%rax)
        add     $32, %rax
        add     $32, %rdx
        cmp     %rsi, %rax
        jb      .L3in
.L3mt:
        cmp     %r14, %rax
        jae     .L3kd
        vmovsd  (%rdx), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%rax), %xmm1, %xmm1
        vmovsd  %xmm1, (%rax)
        add     $8, %rax
        add     $8, %rdx
        jmp     .L3mt
.L3kd:
        add     $8, %r12
        add     %r11, %r13
        dec     %r10
        jnz     .L3k
        add     %r11, %rbx
        add     %rdi, %r15
        dec     %r8
        jnz     .L3row

        vzeroupper
        add     $96, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   mm3, .-mm3
        .section .note.GNU-stack,"",@progbits
