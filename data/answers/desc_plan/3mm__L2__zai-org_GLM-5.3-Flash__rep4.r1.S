/* void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G);
 *
 * G = (A*B)*(C*D):
 *   Phase 1: E = A*B   (ni x nj, contraction over k = nk)
 *   Phase 2: F = C*D   (nj x nl, contraction over m = nm)
 *   Phase 3: G = E*F   (ni x nl, contraction over j = nj)
 *
 * GNU as, AT&T syntax, x86-64 SysV. Uses only AVX (no FMA3, no AVX-512).
 */

        .text
        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Register args: ni=rdi nj=rsi nk=rdx nl=rcx nm=r8 E=r9
         * Stack args (entry rsp): A=+8 B=+16 F=+24 C=+32 D=+40 G=+48
         * After 6 pushes:         A=+56 B=+64 F=+72 C=+80 D=+88 G=+96
         */
        movq    %rsi, %rbx              /* rbx = nj (long-lived) */
        movq    %rcx, %r12              /* r12 = nl (long-lived) */
        movq    %r9,  %r13              /* r13 = E  (long-lived) */
        movq    %rdi, %rbp              /* rbp = ni (long-lived) */

/* ================= Phase 1: E = A * B ================= */
        movq    56(%rsp), %r14          /* r14 = A (running row)   */
        movq    64(%rsp), %r15          /* r15 = B                 */
        movq    %r13, %r10              /* r10 = E (running row)   */
        /* rdi = ni (row counter), rdx = nk (contraction bound) */
.L1row:
        xorl    %esi, %esi              /* j = 0 */
        leaq    -16(%rbx), %rax         /* limit for 16-wide chunks */
.L1c16:
        cmpq    %rax, %rsi
        jg      .L1c8p                  /* j > nj-16 (signed) -> next level */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %r14, %rcx              /* &(A[i][0]) */
        leaq    (%r15,%rsi,8), %r11     /* &B[0][j]   */
        xorl    %r9d, %r9d              /* k = 0 */
.L1k16:
        vbroadcastsd (%rcx), %ymm4
        vmovupd (%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmovupd 32(%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmovupd 64(%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd 96(%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        leaq    (%r11,%rbx,8), %r11     /* next B row */
        addq    $8, %rcx
        incq    %r9
        cmpq    %rdx, %r9
        jb      .L1k16
        vmovupd %ymm0, (%r10,%rsi,8)
        vmovupd %ymm1, 32(%r10,%rsi,8)
        vmovupd %ymm2, 64(%r10,%rsi,8)
        vmovupd %ymm3, 96(%r10,%rsi,8)
        addq    $16, %rsi
        jmp     .L1c16
.L1c8p:
        leaq    -8(%rbx), %rax          /* limit for 8-wide chunks */
.L1c8:
        cmpq    %rax, %rsi
        jg      .L1tail                 /* j > nj-8 (signed) -> tail */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r14, %rcx
        leaq    (%r15,%rsi,8), %r11
        xorl    %r9d, %r9d
.L1k8:
        vbroadcastsd (%rcx), %ymm4
        vmovupd (%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        leaq    (%r11,%rbx,8), %r11
        addq    $8, %rcx
        incq    %r9
        cmpq    %rdx, %r9
        jb      .L1k8
        vmovupd %ymm0, (%r10,%rsi,8)
        addq    $8, %rsi
        jmp     .L1c8
.L1tail:
        cmpq    %rbx, %rsi
        jae     .L1done
        pxor    %xmm0, %xmm0
        movq    %r14, %rcx
        leaq    (%r15,%rsi,8), %r11
        xorl    %r9d, %r9d
.L1ks:
        vmovsd  (%rcx), %xmm1
        vmulsd  (%r11), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        leaq    (%r11,%rbx,8), %r11
        addq    $8, %rcx
        incq    %r9
        cmpq    %rdx, %r9
        jb      .L1ks
        vmovsd  %xmm0, (%r10,%rsi,8)
        incq    %rsi
        jmp     .L1tail
.L1done:
        leaq    (%r10,%rbx,8), %r10     /* advance E row by nj*8 */
        leaq    (%r14,%rdx,8), %r14     /* advance A row by nk*8 */
        decq    %rdi
        jne     .L1row

/* ================= Phase 2: F = C * D ================= */
        movq    80(%rsp), %r14          /* r14 = C (running row) */
        movq    88(%rsp), %r15          /* r15 = D               */
        movq    72(%rsp), %r10          /* r10 = F (running row) */
        movq    %rbx, %rdi              /* row counter = nj      */
        /* r8 = nm (contraction bound), r12 = nl (column bound) */
.L2row:
        xorl    %esi, %esi              /* l = 0 */
        leaq    -16(%r12), %rax
.L2c16:
        cmpq    %rax, %rsi
        jg      .L2c8p
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %r14, %rcx              /* &(C[j][0]) */
        leaq    (%r15,%rsi,8), %r11     /* &D[0][l]   */
        xorl    %r9d, %r9d              /* m = 0 */
.L2k16:
        vbroadcastsd (%rcx), %ymm4
        vmovupd (%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmovupd 32(%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmovupd 64(%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd 96(%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        leaq    (%r11,%r12,8), %r11     /* next D row (stride nl*8) */
        addq    $8, %rcx
        incq    %r9
        cmpq    %r8, %r9
        jb      .L2k16
        vmovupd %ymm0, (%r10,%rsi,8)
        vmovupd %ymm1, 32(%r10,%rsi,8)
        vmovupd %ymm2, 64(%r10,%rsi,8)
        vmovupd %ymm3, 96(%r10,%rsi,8)
        addq    $16, %rsi
        jmp     .L2c16
.L2c8p:
        leaq    -8(%r12), %rax
.L2c8:
        cmpq    %rax, %rsi
        jg      .L2tail
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r14, %rcx
        leaq    (%r15,%rsi,8), %r11
        xorl    %r9d, %r9d
.L2k8:
        vbroadcastsd (%rcx), %ymm4
        vmovupd (%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        leaq    (%r11,%r12,8), %r11
        addq    $8, %rcx
        incq    %r9
        cmpq    %r8, %r9
        jb      .L2k8
        vmovupd %ymm0, (%r10,%rsi,8)
        addq    $8, %rsi
        jmp     .L2c8
.L2tail:
        cmpq    %r12, %rsi
        jae     .L2done
        pxor    %xmm0, %xmm0
        movq    %r14, %rcx
        leaq    (%r15,%rsi,8), %r11
        xorl    %r9d, %r9d
.L2ks:
        vmovsd  (%rcx), %xmm1
        vmulsd  (%r11), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        leaq    (%r11,%r12,8), %r11
        addq    $8, %rcx
        incq    %r9
        cmpq    %r8, %r9
        jb      .L2ks
        vmovsd  %xmm0, (%r10,%rsi,8)
        incq    %rsi
        jmp     .L2tail
.L2done:
        leaq    (%r10,%r12,8), %r10     /* advance F row by nl*8 */
        leaq    (%r14,%r8,8), %r14      /* advance C row by nm*8 */
        decq    %rdi
        jne     .L2row

/* ================= Phase 3: G = E * F ================= */
        movq    96(%rsp), %r10          /* r10 = G (running row) */
        movq    72(%rsp), %r14          /* r14 = F               */
        movq    %rbp, %rdi              /* row counter = ni      */
        movq    %r13, %rbp              /* rbp = E (running row) */
        /* rbx = nj (contraction bound), r12 = nl (column bound) */
.L3row:
        xorl    %esi, %esi              /* l = 0 */
        leaq    -16(%r12), %rax
.L3c16:
        cmpq    %rax, %rsi
        jg      .L3c8p
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %rbp, %rcx              /* &(E[i][0]) */
        leaq    (%r14,%rsi,8), %r11     /* &F[0][l]   */
        xorl    %r9d, %r9d              /* j = 0 */
.L3k16:
        vbroadcastsd (%rcx), %ymm4
        vmovupd (%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmovupd 32(%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmovupd 64(%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd 96(%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        leaq    (%r11,%r12,8), %r11     /* next F row (stride nl*8) */
        addq    $8, %rcx
        incq    %r9
        cmpq    %rbx, %r9
        jb      .L3k16
        vmovupd %ymm0, (%r10,%rsi,8)
        vmovupd %ymm1, 32(%r10,%rsi,8)
        vmovupd %ymm2, 64(%r10,%rsi,8)
        vmovupd %ymm3, 96(%r10,%rsi,8)
        addq    $16, %rsi
        jmp     .L3c16
.L3c8p:
        leaq    -8(%r12), %rax
.L3c8:
        cmpq    %rax, %rsi
        jg      .L3tail
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rbp, %rcx
        leaq    (%r14,%rsi,8), %r11
        xorl    %r9d, %r9d
.L3k8:
        vbroadcastsd (%rcx), %ymm4
        vmovupd (%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        leaq    (%r11,%r12,8), %r11
        addq    $8, %rcx
        incq    %r9
        cmpq    %rbx, %r9
        jb      .L3k8
        vmovupd %ymm0, (%r10,%rsi,8)
        addq    $8, %rsi
        jmp     .L3c8
.L3tail:
        cmpq    %r12, %rsi
        jae     .L3done
        pxor    %xmm0, %xmm0
        movq    %rbp, %rcx
        leaq    (%r14,%rsi,8), %r11
        xorl    %r9d, %r9d
.L3ks:
        vmovsd  (%rcx), %xmm1
        vmulsd  (%r11), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        leaq    (%r11,%r12,8), %r11
        addq    $8, %rcx
        incq    %r9
        cmpq    %rbx, %r9
        jb      .L3ks
        vmovsd  %xmm0, (%r10,%rsi,8)
        incq    %rsi
        jmp     .L3tail
.L3done:
        leaq    (%r10,%r12,8), %r10     /* advance G row by nl*8 */
        leaq    (%rbp,%rbx,8), %rbp     /* advance E row by nj*8 */
        decq    %rdi
        jne     .L3row

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm3, .-mm3
