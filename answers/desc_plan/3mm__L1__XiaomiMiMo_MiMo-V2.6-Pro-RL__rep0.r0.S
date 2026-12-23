/* mm3 — three row-major matrix products
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D,
 *          double *G);
 *
 *   E = A * B   (ni x nk) * (nk x nj)  ->  E (ni x nj)
 *   F = C * D   (nj x nm) * (nm x nl)  ->  F (nj x nl)
 *   G = E * F   (ni x nj) * (nj x nl)  ->  G (ni x nl)
 *
 * Implementation: i-outer / k-middle / j-inner ("i,k,j") order, so every
 * inner loop is a streaming saxpy over the columns of one destination row.
 * Inner loops are vectorised with AVX 256-bit packed doubles (4 per ymm)
 * plus a scalar prefix of ncol & 3 elements.  Every output element
 * accumulates k in increasing order using separate multiply and add (no
 * FMA), so the rounding matches a naive left-to-right reference.
 *
 * Note: a destination row is zeroed exactly once per row, *before* the
 * k-loop (not before each k step), and afterwards it is accumulated over
 * all k.
 */

        .text
        .globl  mm3
        .type   mm3, @function
mm3:
        /* ------------------------- prologue ------------------------- */
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp

        movq    %r9, -48(%rbp)              /* E (spilled) */

        movq    %rdi, %r12                  /* ni */
        movq    %rsi, %r13                  /* nj */
        movq    %rdx, %rbx                  /* nk */
        movq    %rcx, %r14                  /* nl */
        movq    %r8,  %r15                  /* nm */

        /* ================ Phase 1 : E = A * B ================ */
        /* nout = ni (r8), nkin = nk (r9), ncol = nj (r13)            */
        leaq    (,%r13,8), %rdx             /* row stride 8*nj        */
        movq    %r12, %r8                   /* row counter = ni       */
        movq    -48(%rbp), %rsi             /* dest row base = E      */
        movq    16(%rbp), %r10              /* left  = A  (+8 / k)    */
        movq    24(%rbp), %r11              /* right = B  (+8*nj / k) */

.L1_i:
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %rsi, %rdi
        movq    %r13, %rcx
        shrq    $2, %rcx                    /* vec count = ncol >> 2  */
        testq   %rcx, %rcx
        je      .L1_ct
.L1_cz:                                     /* clear 4 doubles        */
        vmovupd %ymm3, (%rdi)
        addq    $32, %rdi
        decq    %rcx
        jne     .L1_cz
.L1_ct:
        movq    %r13, %rax
        andq    $3, %rax                    /* tail count = ncol & 3  */
        testq   %rax, %rax
        je      .L1_ce
.L1_ctz:                                    /* clear 1 double         */
        vmovsd  %xmm3, (%rdi)
        addq    $8, %rdi
        decq    %rax
        jne     .L1_ctz
.L1_ce:
        movq    %rbx, %r9                   /* k counter = nk         */
.L1_k:
        vbroadcastsd (%r10), %ymm0          /* a = A[i][k]            */
        movq    %rsi, %rdi
        movq    %r13, %rax
        andq    $3, %rax
        movq    %r13, %rcx
        shrq    $2, %rcx
        testq   %rax, %rax
        je      .L1_sv
.L1_sl:                                     /* scalar prefix          */
        vmovsd  (%r11), %xmm1
        vmovsd  (%rdi), %xmm2
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  %xmm2, %xmm1, %xmm2
        vmovsd  %xmm2, (%rdi)
        addq    $8, %rdi
        addq    $8, %r11
        decq    %rax
        jne     .L1_sl
.L1_sv:
        testq   %rcx, %rcx
        je      .L1_ve
.L1_vl:                                     /* AVX body: 4 doubles    */
        vmovupd (%r11), %ymm1
        vmovupd (%rdi), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm2
        vmovupd %ymm2, (%rdi)
        addq    $32, %rdi
        addq    $32, %r11
        decq    %rcx
        jne     .L1_vl
.L1_ve:
        addq    $8, %r10                    /* next k of A            */
        decq    %r9
        jne     .L1_k
        addq    %rdx, %rsi                  /* next row of E          */
        decq    %r8
        jne     .L1_i

        /* ================ Phase 2 : F = C * D ================ */
        /* nout = nj (r8), nkin = nm (r9), ncol = nl (r14)            */
        leaq    (,%r14,8), %rdx             /* row stride 8*nl        */
        movq    %r13, %r8                   /* row counter = nj       */
        movq    32(%rbp), %rsi              /* dest row base = F      */
        movq    40(%rbp), %r10              /* left  = C  (+8 / k)    */
        movq    48(%rbp), %r11              /* right = D  (+8*nl / k) */

.L2_i:
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %rsi, %rdi
        movq    %r14, %rcx
        shrq    $2, %rcx
        testq   %rcx, %rcx
        je      .L2_ct
.L2_cz:
        vmovupd %ymm3, (%rdi)
        addq    $32, %rdi
        decq    %rcx
        jne     .L2_cz
.L2_ct:
        movq    %r14, %rax
        andq    $3, %rax
        testq   %rax, %rax
        je      .L2_ce
.L2_ctz:
        vmovsd  %xmm3, (%rdi)
        addq    $8, %rdi
        decq    %rax
        jne     .L2_ctz
.L2_ce:
        movq    %r15, %r9                   /* k counter = nm         */
.L2_k:
        vbroadcastsd (%r10), %ymm0          /* a = C[i][k]            */
        movq    %rsi, %rdi
        movq    %r14, %rax
        andq    $3, %rax
        movq    %r14, %rcx
        shrq    $2, %rcx
        testq   %rax, %rax
        je      .L2_sv
.L2_sl:
        vmovsd  (%r11), %xmm1
        vmovsd  (%rdi), %xmm2
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  %xmm2, %xmm1, %xmm2
        vmovsd  %xmm2, (%rdi)
        addq    $8, %rdi
        addq    $8, %r11
        decq    %rax
        jne     .L2_sl
.L2_sv:
        testq   %rcx, %rcx
        je      .L2_ve
.L2_vl:
        vmovupd (%r11), %ymm1
        vmovupd (%rdi), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm2
        vmovupd %ymm2, (%rdi)
        addq    $32, %rdi
        addq    $32, %r11
        decq    %rcx
        jne     .L2_vl
.L2_ve:
        addq    $8, %r10                    /* next k of C            */
        decq    %r9
        jne     .L2_k
        addq    %rdx, %rsi                  /* next row of F          */
        decq    %r8
        jne     .L2_i

        /* ================ Phase 3 : G = E * F ================ */
        /* nout = ni (r8), nkin = nj (r9), ncol = nl (r14)            */
        leaq    (,%r14,8), %rdx             /* row stride 8*nl        */
        movq    %r12, %r8                   /* row counter = ni       */
        movq    56(%rbp), %rsi              /* dest row base = G      */
        movq    -48(%rbp), %r10             /* left  = E  (+8 / k)    */
        movq    32(%rbp), %r11              /* right = F  (+8*nl / k) */

.L3_i:
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %rsi, %rdi
        movq    %r14, %rcx
        shrq    $2, %rcx
        testq   %rcx, %rcx
        je      .L3_ct
.L3_cz:
        vmovupd %ymm3, (%rdi)
        addq    $32, %rdi
        decq    %rcx
        jne     .L3_cz
.L3_ct:
        movq    %r14, %rax
        andq    $3, %rax
        testq   %rax, %rax
        je      .L3_ce
.L3_ctz:
        vmovsd  %xmm3, (%rdi)
        addq    $8, %rdi
        decq    %rax
        jne     .L3_ctz
.L3_ce:
        movq    %r13, %r9                   /* k counter = nj         */
.L3_k:
        vbroadcastsd (%r10), %ymm0          /* a = E[i][k]            */
        movq    %rsi, %rdi
        movq    %r14, %rax
        andq    $3, %rax
        movq    %r14, %rcx
        shrq    $2, %rcx
        testq   %rax, %rax
        je      .L3_sv
.L3_sl:
        vmovsd  (%r11), %xmm1
        vmovsd  (%rdi), %xmm2
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  %xmm2, %xmm1, %xmm2
        vmovsd  %xmm2, (%rdi)
        addq    $8, %rdi
        addq    $8, %r11
        decq    %rax
        jne     .L3_sl
.L3_sv:
        testq   %rcx, %rcx
        je      .L3_ve
.L3_vl:
        vmovupd (%r11), %ymm1
        vmovupd (%rdi), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm2
        vmovupd %ymm2, (%rdi)
        addq    $32, %rdi
        addq    $32, %r11
        decq    %rcx
        jne     .L3_vl
.L3_ve:
        addq    $8, %r10                    /* next k of E            */
        decq    %r9
        jne     .L3_k
        addq    %rdx, %rsi                  /* next row of G          */
        decq    %r8
        jne     .L3_i

        /* ------------------------- epilogue ------------------------- */
        vzeroupper
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm3, .-mm3
        .section .note.GNU-stack,"",@progbits
