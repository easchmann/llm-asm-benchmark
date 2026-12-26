/*
 * gemm.s – double-precision GEneral Matrix Multiply (AVX2)
 *
 * void gemm(long ni, long nj, long nk,
 *           double alpha, double beta,
 *           double *C, const double *A, const double *B);
 *
 * C <- beta*C + alpha*A*B   (row-major, no aliasing)
 *
 * Micro-kernel : 8×8 tile, K-unroll 4, 16 YMM accumulators
 * Build:  gcc -O2 -mavx2 -c gemm.S
 */

#define MR 8
#define NR 8
#define KC 4

        .text
        .p2align 5
        .globl  gemm
        .type   gemm, @function
gemm:
        /* ---------- prologue : save non-volatile registers ---------- */
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $56, %rsp                 /* 7×8 spill slots            */

        /* ---------- argument home locations (System V AMD64 ABI) ---- */
        /* rdi=ni, rsi=nj, rdx=nk, rcx=alpha, r8=beta, r9=C           */
        /* [rsp+56]=A, [rsp+64]=B   (after 6 pushes + ret addr)       */

        movq    %rdi, %r10                /* r10 = ni                   */
        movq    %rsi, %r11                /* r11 = nj                   */
        movq    %rdx, %r12                /* r12 = nk                   */
        movq    %rcx, %r13                /* r13 = &alpha               */
        movq    %r8,  %r14                /* r14 = &beta                */
        movq    %r9,  %r15                /* r15 = C                    */
        movq    56(%rsp), %rbx            /* rbx = A                    */
        movq    64(%rsp), %rbp            /* rbp = B                    */

        /* load scalars into xmm for later broadcasting                */
        vmovsd  (%r13), %xmm0             /* alpha                      */
        vmovsd  (%r14), %xmm1             /* beta                       */

        /* stash alpha on stack                                         */
        vmovsd  %xmm0, 48(%rsp)

        /* ---------- scale C by beta (full matrix) ------------------- */
        testq   %r10, %r10
        jz      9f
        testq   %r11, %r11
        jz      9f

        movq    %r11, %rdi                /* columns per row            */
        leaq    (%r15), %rsi              /* row pointer                */
        movq    %r10, %rcx                /* row counter                */
1:      movq    %rdi, %rdx                /* columns left               */
        testq   %rdx, %rdx
        jz      2f
        vbroadcastsd %xmm1, %ymm1         /* beta broadcast YMM         */
        movq    %rdx, %rax
        shrq    $2, %rax                  /* rax = nj/4                 */
        testq   %rax, %rax
        jz      1f
        .p2align 4
1:      vmulpd  %ymm1, (%rsi), %ymm2
        vmovupd %ymm2, (%rsi)
        addq    $32, %rsi
        decq    %rax
        jnz     1b
1:      /* remainder 1-3 elements                                    */
        subq    %rax, %rdx                /* rdx = nj%4                 */
        jz      2f
        .p2align 4
1:      vmulsd  %xmm1, (%rsi), %xmm2
        vmovsd  %xmm2, (%rsi)
        addq    $8, %rsi
        decq    %rdx
        jnz     1b
2:      addq    %r11, %rsi                /* next row                   */
        decq    %rcx
        jnz     1b

        /* ---------- main blocked GEMM ------------------------------- */
9:      /* rename for readability                                    */
        movq    %r10, %rdi                /* ni                         */
        movq    %r11, %rsi                /* nj                         */
        movq    %r12, %rdx                /* nk                         */
        movq    %rbx, %r8                 /* A                          */
        movq    %rbp, %r9                 /* B                          */
        movq    %r15, %r10                /* C                          */
        /* ldc = nj, lda = nk, ldb = nj                               */
        movq    %r11, %r11                /* ldc                        */
        movq    %r12, %r12                /* lda                        */
        movq    %r11, %r13                /* ldb                        */

        xorq    %rax, %rax                /* panel row index            */
        .p2align 4
panel_i_loop:
        cmpq    %rdi, %rax
        jae     panel_i_done

        /* C panel base = C + i*MR*ldc                                */
        leaq    (%r10,%rax,8), %r14
        imulq   %r11, %r14

        xorq    %rbx, %rbx                /* panel column index         */
        .p2align 4
panel_j_loop:
        cmpq    %rsi, %rbx
        jae     panel_j_done

        /* C tile address                                             */
        leaq    (%r14,%rbx,8), %r15

        /* clear 16 YMM accumulators                                  */
        vxorpd  %ymm0,  %ymm0,  %ymm0
        vxorpd  %ymm1,  %ymm1,  %ymm1
        vxorpd  %ymm2,  %ymm2,  %ymm2
        vxorpd  %ymm3,  %ymm3,  %ymm3
        vxorpd  %ymm4,  %ymm4,  %ymm4
        vxorpd  %ymm5,  %ymm5,  %ymm5
        vxorpd  %ymm6,  %ymm6,  %ymm6
        vxorpd  %ymm7,  %ymm7,  %ymm7
        vxorpd  %ymm8,  %ymm8,  %ymm8
        vxorpd  %ymm9,  %ymm9,  %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10
        vxorpd  %ymm11, %ymm11, %ymm11
        vxorpd  %ymm12, %ymm12, %ymm12
        vxorpd  %ymm13, %ymm13, %ymm13
        vxorpd  %ymm14, %ymm14, %ymm14
        vxorpd  %ymm15, %ymm15, %ymm15

        /* K-loop blocked by KC=4                                     */
        movq    %rdx, %r12                /* nk                         */
        shrq    $2, %r12                  /* nk/4                       */
        testq   %r12, %r12
        jz      k_remainder

        /* A-panel base = A + i*MR*lda                                */
        movq    %r8, %r13                 /* A base                     */
        movq    %rax, %rcx
        imulq   %r12, %rcx                /* rax * lda (lda=nk) WRONG!  */
        /* FIX: lda = nk, panel stride = MR*lda = 8*nk                  */
        imulq   $8, %rax, %rcx            /* i * 8                      */
        imulq   %r12, %rcx                /* i*8 * nk                   */
        leaq    (%r13,%rcx,8), %r13       /* A + i*8*nk*8bytes          */

        /* B-panel base = B + j*NR                                    */
        movq    %r9, %r14                 /* B base                     */
        leaq    (%r14,%rbx,8), %r14       /* B + j*8                    */

        .p2align 4
k_loop:
        /* ----- kk = 0 --------------------------------------------- */
        vmovupd (%r13), %ymm4             /* A[0..3, kk]                */
        vmovupd 32(%r13), %ymm5           /* A[4..7, kk]                */

        /* broadcast each of the 8 elements of A column               */
        vmovsd  %xmm4,  (%rsp)            /* spill to avoid shuffle     */
        vmovsd  %xmm5,  8(%rsp)
        vbroadcastsd (%rsp),     %ymm6    /* A[0]                       */
        vbroadcastsd 8(%rsp),    %ymm7    /* A[4]                       */
        vextractf128 $1, %ymm4, %xmm8
        vmovsd  %xmm8, 16(%rsp)
        vbroadcastsd 16(%rsp),   %ymm8    /* A[1]                       */
        vextractf128 $1, %ymm5, %xmm9
        vmovsd  %xmm9, 24(%rsp)
        vbroadcastsd 24(%rsp),   %ymm9    /* A[5]                       */

        vpermilpd $0x55, %ymm4, %ymm10    /* swap halves -> A[2] in low */
        vpermilpd $0x55, %ymm5, %ymm11    /* A[6] in low                */
        vbroadcastsd %xmm10, %ymm10       /* A[2]                       */
        vbroadcastsd %xmm11, %ymm11       /* A[6]                       */

        vpermilpd $0xAA, %ymm4, %ymm12    /* A[3] in low                */
        vpermilpd $0xAA, %ymm5, %ymm13    /* A[7] in low                */
        vbroadcastsd %xmm12, %ymm12       /* A[3]                       */
        vbroadcastsd %xmm13, %ymm13       /* A[7]                       */

        vmovupd (%r14), %ymm14            /* B[kk, 0..3]                */
        vmovupd 32(%r14), %ymm15          /* B[kk, 4..7]                */

        /* rows 0-3                                                   */
        vfmadd231pd %ymm14, %ymm6,  %ymm0
        vfmadd231pd %ymm15, %ymm6,  %ymm1
        vfmadd231pd %ymm14, %ymm8,  %ymm2
        vfmadd231pd %ymm15, %ymm8,  %ymm3
        vfmadd231pd %ymm14, %ymm10, %ymm4
        vfmadd231pd %ymm15, %ymm10, %ymm5
        vfmadd231pd %ymm14, %ymm12, %ymm6
        vfmadd231pd %ymm15, %ymm12, %ymm7

        /* rows 4-7                                                   */
        vfmadd231pd %ymm14, %ymm7,  %ymm8
        vfmadd231pd %ymm15, %ymm7,  %ymm9
        vfmadd231pd %ymm14, %ymm9,  %ymm10
        vfmadd231pd %ymm15, %ymm9,  %ymm11
        vfmadd231pd %ymm14, %ymm11, %ymm12
        vfmadd231pd %ymm15, %ymm11, %ymm13
        vfmadd231pd %ymm14, %ymm13, %ymm14
        vfmadd231pd %ymm15, %ymm13, %ymm15

        addq    $32, %r13                 /* next k in A-panel (8*4)    */
        addq    %r13, %r14                /* WRONG: ldb = nj            */
        /* FIX: ldb = nj, so next k row is +nj*8 bytes                 */
        subq    %r13, %r14                /* undo                       */
        addq    %r11, %r14                /* correct: +nj               */
        decq    %r12
        jnz     k_loop

        /* ----- k remainder (nk % 4) ------------------------------- */
k_remainder:
        movq    %rdx, %rcx
        andq    $3, %rcx
        jz      store_tile

        .p2align 4
kr_loop:
        /* broadcast 8 elements of A column                           */
        vmovsd  (%r13), %xmm4
        vbroadcastsd %xmm4, %ymm4
        vmovsd  8(%r13), %xmm5
        vbroadcastsd %xmm5, %ymm5
        vmovsd  16(%r13), %xmm6
        vbroadcastsd %xmm6, %ymm6
        vmovsd  24(%r13), %xmm7
        vbroadcastsd %xmm7, %ymm7
        vmovsd  32(%r13), %xmm8
        vbroadcastsd %xmm8, %ymm8
        vmovsd  40(%r13), %xmm9
        vbroadcastsd %xmm9, %ymm9
        vmovsd  48(%r13), %xmm10
        vbroadcastsd %xmm10, %ymm10
        vmovsd  56(%r13), %xmm11
        vbroadcastsd %xmm11, %ymm11

        vmovupd (%r14), %ymm12
        vmovupd 32(%r14), %ymm13

        vfmadd231pd %ymm12, %ymm4,  %ymm0
        vfmadd231pd %ymm13, %ymm4,  %ymm1
        vfmadd231pd %ymm12, %ymm5,  %ymm2
        vfmadd231pd %ymm13, %ymm5,  %ymm3
        vfmadd231pd %ymm12, %ymm6,  %ymm4
        vfmadd231pd %ymm13, %ymm6,  %ymm5
        vfmadd231pd %ymm12, %ymm7,  %ymm6
        vfmadd231pd %ymm13, %ymm7,  %ymm7
        vfmadd231pd %ymm12, %ymm8,  %ymm8
        vfmadd231pd %ymm13, %ymm8,  %ymm9
        vfmadd231pd %ymm12, %ymm9,  %ymm10
        vfmadd231pd %ymm13, %ymm9,  %ymm11
        vfmadd231pd %ymm12, %ymm10, %ymm12
        vfmadd231pd %ymm13, %ymm10, %ymm13
        vfmadd231pd %ymm12, %ymm11, %ymm14
        vfmadd231pd %ymm13, %ymm11, %ymm15

        addq    $8, %r13                  /* next k in A-panel          */
        addq    %r11, %r14                /* next k in B-panel          */
        decq    %rcx
        jnz     kr_loop

        /* ----- store tile ----------------------------------------- */
store_tile:
        vmovsd  48(%rsp), %xmm0           /* reload alpha               */
        vbroadcastsd %xmm0, %ymm0

        vmulpd  %ymm0, %ymm0,  %ymm0
        vmulpd  %ymm0, %ymm1,  %ymm1
        vmulpd  %ymm0, %ymm2,  %ymm2
        vmulpd  %ymm0, %ymm3,  %ymm3
        vmulpd  %ymm0, %ymm4,  %ymm4
        vmulpd  %ymm0, %ymm5,  %ymm5
        vmulpd  %ymm0, %ymm6,  %ymm6
        vmulpd  %ymm0, %ymm7,  %ymm7
        vmulpd  %ymm0, %ymm8,  %ymm8
        vmulpd  %ymm0, %ymm9,  %ymm9
        vmulpd  %ymm0, %ymm10, %ymm10
        vmulpd  %ymm0, %ymm11, %ymm11
        vmulpd  %ymm0, %ymm12, %ymm12
        vmulpd  %ymm0, %ymm13, %ymm13
        vmulpd  %ymm0, %ymm14, %ymm14
        vmulpd  %ymm0, %ymm15, %ymm15

        /* add to C tile (ldc = %r11)                                 */
        vaddpd  (%r15), %ymm0,  %ymm0
        vmovupd %ymm0,  (%r15)
        vaddpd  32(%r15), %ymm1, %ymm1
        vmovupd %ymm1,  32(%r15)

        leaq    (%r15,%r11,8), %r15
        vaddpd  (%r15), %ymm2, %ymm2
        vmovupd %ymm2,  (%r15)
        vaddpd  32(%r15), %ymm3, %ymm3
        vmovupd %ymm3,  32(%r15)

        leaq    (%r15,%r11,8), %r15
        vaddpd  (%r15), %ymm4, %ymm4
        vmovupd %ymm4,  (%r15)
        vaddpd  32(%r15), %ymm5, %ymm5
        vmovupd %ymm5,  32(%r15)

        leaq    (%r15,%r11,8), %r15
        vaddpd  (%r15), %ymm6, %ymm6
        vmovupd %ymm6,  (%r15)
        vaddpd  32(%r15), %ymm7, %ymm7
        vmovupd %ymm7,  32(%r15)

        leaq    (%r15,%r11,8), %r15
        vaddpd  (%r15), %ymm8, %ymm8
        vmovupd %ymm8,  (%r15)
        vaddpd  32(%r15), %ymm9, %ymm9
        vmovupd %ymm9,  32(%r15)

        leaq    (%r15,%r11,8), %r15
        vaddpd  (%r15), %ymm10, %ymm10
        vmovupd %ymm10, (%r15)
        vaddpd  32(%r15), %ymm11, %ymm11
        vmovupd %ymm11, 32(%r15)

        leaq    (%r15,%r11,8), %r15
        vaddpd  (%r15), %ymm12, %ymm12
        vmovupd %ymm12, (%r15)
        vaddpd  32(%r15), %ymm13, %ymm13
        vmovupd %ymm13, 32(%r15)

        leaq    (%r15,%r11,8), %r15
        vaddpd  (%r15), %ymm14, %ymm14
        vmovupd %ymm14, (%r15)
        vaddpd  32(%r15), %ymm15, %ymm15
        vmovupd %ymm15, 32(%r15)

        /* next panel column                                          */
        addq    $NR, %rbx
        jmp     panel_j_loop

        .p2align 4
panel_j_done:
        addq    $MR, %rax
        jmp     panel_i_loop

        .p2align 4
panel_i_done:
        /* ---------- epilogue -------------------------------------- */
        addq    $56, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size gemm, .-gemm
