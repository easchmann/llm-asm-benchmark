/*  mm3(long ni, long nj, long nk, long nl, long nm,
 *      double *E, const double *A, const double *B,
 *      double *F, const double *C, const double *D, double *G)
 *
 *      E = A (ni x nk) * B (nk x nj)          (row major)
 *      F = C (nj x nm) * D (nm x nl)          (row major)
 *      G = E (ni x nj) * F (nj x nl)          (row major)
 *
 *  Each product is evaluated with the standard "32 columns of C
 *  accumulated in ymm registers while streaming the rows of the right
 *  hand operand" scheme; leftovers are taken by a 4-wide kernel and,
 *  finally, by a scalar kernel.  No external code is called.
 */

        .text

/*--------------------------------------------------------------------------
 *  MATMUL  id
 *
 *      *pC = *pA * *pB
 *          A : m  x kd   (row length kd)
 *          B : kd x n    (row length n)
 *          C : m  x n    (row length n)   -- completely overwritten
 *
 *  Input registers (all preserved only conceptually, all destroyed):
 *      %r12 = m     %r13 = kd    %r14 = n
 *      %r15 = pA    %rbx = pB    %r11 = pC
 *  Scratch: %rax,%rcx,%rdx,%rsi,%rdi,%r8,%r9,%r10 and ymm/xmm.
 *------------------------------------------------------------------------*/
        .macro  MATMUL id

        testq   %r12, %r12
        je      .Lm3end\id
        testq   %r13, %r13
        je      .Lm3end\id

.Lm3row\id:
        leaq    (,%r14,8), %r8              /* bytes of one row of B/C    */
        movq    %rbx, %rsi                  /* pB cursor for this row    */
        movq    %r11, %rdi                  /* pC cursor for this row    */

/* ---------------- blocks of 32 columns -------------------------------- */
.Lm3b32\id:
        cmpq    $256, %r8
        jb      .Lm3b4\id

        movq    %r15, %rdx                  /* pA cursor                 */
        movq    %rsi, %r9                   /* pB cursor over k          */
        movq    %r13, %rcx                  /* k counter                 */

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7

.Lm3k32\id:
        vbroadcastsd (%rdx), %ymm8          /* a = A[i][k]               */

        vmovupd (%r9), %ymm9                /* B[k][j .. j+3]            */
        vmovupd 32(%r9), %ymm10
        vmovupd 64(%r9), %ymm11
        vmovupd 96(%r9), %ymm12

        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm0, %ymm9, %ymm0
        vmulpd  %ymm8, %ymm10, %ymm10
        vaddpd  %ymm1, %ymm10, %ymm1
        vmulpd  %ymm8, %ymm11, %ymm11
        vaddpd  %ymm2, %ymm11, %ymm2
        vmulpd  %ymm8, %ymm12, %ymm12
        vaddpd  %ymm3, %ymm12, %ymm3

        vmovupd 128(%r9), %ymm9
        vmovupd 160(%r9), %ymm10
        vmovupd 192(%r9), %ymm11
        vmovupd 224(%r9), %ymm12

        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm4, %ymm9, %ymm4
        vmulpd  %ymm8, %ymm10, %ymm10
        vaddpd  %ymm5, %ymm10, %ymm5
        vmulpd  %ymm8, %ymm11, %ymm11
        vaddpd  %ymm6, %ymm11, %ymm6
        vmulpd  %ymm8, %ymm12, %ymm12
        vaddpd  %ymm7, %ymm12, %ymm7

        addq    $8, %rdx                    /* next A element            */
        leaq    (%r9,%r14,8), %r9           /* next row of B             */
        decq    %rcx
        jne     .Lm3k32\id

        vmovupd %ymm0, (%rdi)               /* store the 32 results      */
        vmovupd %ymm1, 32(%rdi)
        vmovupd %ymm2, 64(%rdi)
        vmovupd %ymm3, 96(%rdi)
        vmovupd %ymm4, 128(%rdi)
        vmovupd %ymm5, 160(%rdi)
        vmovupd %ymm6, 192(%rdi)
        vmovupd %ymm7, 224(%rdi)

        addq    $256, %rsi
        addq    $256, %rdi
        subq    $256, %r8
        jmp     .Lm3b32\id

/* ---------------- blocks of 4 columns --------------------------------- */
.Lm3b4\id:
        cmpq    $32, %r8
        jb      .Lm3b1\id

        movq    %r15, %rdx
        movq    %rsi, %r9
        movq    %r13, %rcx
        vxorpd  %ymm0, %ymm0, %ymm0

.Lm3k4\id:
        vbroadcastsd (%rdx), %ymm8
        vmovupd (%r9), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm0, %ymm9, %ymm0
        addq    $8, %rdx
        leaq    (%r9,%r14,8), %r9
        decq    %rcx
        jne     .Lm3k4\id

        vmovupd %ymm0, (%rdi)
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $32, %r8
        jmp     .Lm3b4\id

/* ---------------- remaining single columns ---------------------------- */
.Lm3b1\id:
        testq   %r8, %r8
        je      .Lm3next\id

        movq    %r15, %rdx
        movq    %rsi, %r9
        movq    %r13, %rcx
        vxorpd  %xmm0, %xmm0, %xmm0

.Lm3k1\id:
        vmovsd  (%rdx), %xmm1
        vmovsd  (%r9), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vaddsd  %xmm0, %xmm2, %xmm0
        addq    $8, %rdx
        leaq    (%r9,%r14,8), %r9
        decq    %rcx
        jne     .Lm3k1\id

        vmovsd  %xmm0, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        subq    $8, %r8
        jmp     .Lm3b1\id

/* ---------------- next row -------------------------------------------- */
.Lm3next\id:
        leaq    (%r15,%r13,8), %r15         /* A row advance             */
        leaq    (%r11,%r14,8), %r11         /* C row advance             */
        decq    %r12
        jne     .Lm3row\id

.Lm3end\id:
        .endm

/*------------------------------------------------------------------------*/
        .p2align 4
        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $48, %rsp

        /* save the register passed arguments */
        movq    %rdi, -48(%rbp)             /* ni */
        movq    %rsi, -56(%rbp)             /* nj */
        movq    %rdx, -64(%rbp)             /* nk */
        movq    %rcx, -72(%rbp)             /* nl */
        movq    %r8,  -80(%rbp)             /* nm */
        movq    %r9,  -88(%rbp)             /* E  */
        /* stack arguments:  A 16(%rbp), B 24(%rbp), F 32(%rbp),
                             C 40(%rbp), D 48(%rbp), G 56(%rbp)        */

        /* ---------------- E = A (ni x nk) * B (nk x nj) ---------------- */
        movq    -48(%rbp), %r12             /* m  = ni */
        movq    -64(%rbp), %r13             /* kd = nk */
        movq    -56(%rbp), %r14             /* n  = nj */
        movq    16(%rbp),  %r15             /* pA = A  */
        movq    24(%rbp),  %rbx             /* pB = B  */
        movq    -88(%rbp), %r11             /* pC = E  */
        MATMUL 1

        /* ---------------- F = C (nj x nm) * D (nm x nl) ---------------- */
        movq    -56(%rbp), %r12             /* m  = nj */
        movq    -80(%rbp), %r13             /* kd = nm */
        movq    -72(%rbp), %r14             /* n  = nl */
        movq    40(%rbp),  %r15             /* pA = C  */
        movq    48(%rbp),  %rbx             /* pB = D  */
        movq    32(%rbp),  %r11             /* pC = F  */
        MATMUL 2

        /* ---------------- G = E (ni x nj) * F (nj x nl) ---------------- */
        movq    -48(%rbp), %r12             /* m  = ni */
        movq    -56(%rbp), %r13             /* kd = nj */
        movq    -72(%rbp), %r14             /* n  = nl */
        movq    -88(%rbp), %r15             /* pA = E  */
        movq    32(%rbp),  %rbx             /* pB = F  */
        movq    56(%rbp),  %r11             /* pC = G  */
        MATMUL 3

        vzeroupper

        addq    $48, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm3, .-mm3

        .section        .note.GNU-stack,"",@progbits
