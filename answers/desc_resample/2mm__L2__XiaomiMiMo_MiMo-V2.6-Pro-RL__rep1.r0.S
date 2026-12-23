/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D);
 *
 *   D = alpha * A * B * C + beta * D
 *
 * tmp (ni x nj) is used as scratch for the intermediate A*B.
 *
 * Implementation:
 *   Phase 1:  tmp = A*B                      (i,j,k ordered so that the
 *                                              inner loop runs over k and
 *                                              accumulates 32 j-elements in
 *                                              ymm registers)
 *   Phase 2:  D   = beta*D + alpha*(tmp*C)   (i,l,j ordered so that the
 *                                              inner loop runs over j and
 *                                              accumulates 32 l-elements in
 *                                              ymm registers)
 * Remainder columns/values are handled by a 4-wide kernel and by scalar
 * loops.  All loads/stores use unaligned vector ops (no alignment assumed).
 *
 * GNU as, AT&T syntax, x86-64 System V ABI, AVX/AVX2 only.
 */

        .text
        .p2align 4
        .globl  mm2
        .type   mm2, @function
mm2:
        /* ------------- prologue: save callee-saved registers ------- */
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        /* after 6 pushes:  56(%rsp) = B, 64(%rsp) = C, 72(%rsp) = D */

        movq    %rdi, %r12              /* r12 = ni                    */
        movq    %rsi, %r13              /* r13 = nj                    */
        movq    %rdx, %r14              /* r14 = nk                    */
        movq    %rcx, %r15              /* r15 = nl                    */
        movq    %r8,  %rbx              /* rbx = tmp                   */
        movq    %r9,  %rbp              /* rbp = A                     */
        vmovapd %xmm0, %xmm15           /* xmm15 = alpha               */
        vmovapd %xmm1, %xmm14           /* xmm14 = beta                */

        /* ==================================================================
         * Phase 1 :  tmp = A * B
         * ================================================================== */
        movq    %r13, %r11
        shlq    $3, %r11                /* r11 = nj*8  (row stride B/tmp)  */
        xorq    %rax, %rax              /* i = 0                           */

.L_i1:
        cmpq    %r12, %rax
        jge     .L_phase2

        /* Arow = &A[i][0] , Trow = &tmp[i][0] */
        movq    %rax, %rdi
        imulq   %r14, %rdi              /* i * nk                          */
        leaq    (%rbp,%rdi,8), %r9      /* r9  = &A[i][0]                  */
        movq    %rax, %rdi
        imulq   %r13, %rdi              /* i * nj                          */
        leaq    (%rbx,%rdi,8), %rsi     /* rsi = &tmp[i][0] + j*8          */

        xorq    %rdx, %rdx              /* j = 0                           */

.L_j1:                                  /* dispatch on remaining width     */
        movq    %r13, %rdi              /* rem = nj - j                    */
        subq    %rdx, %rdi
        cmpq    $32, %rdi
        jl      .L_j1_v4

        /* ---- 32 j-elements : 8 accumulators over k ---- */
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3
        vpxor   %ymm4, %ymm4, %ymm4
        vpxor   %ymm5, %ymm5, %ymm5
        vpxor   %ymm6, %ymm6, %ymm6
        vpxor   %ymm7, %ymm7, %ymm7

        movq    56(%rsp), %rcx          /* B                               */
        leaq    (%rcx,%rdx,8), %rcx     /* rcx = &B[0][j]                  */
        movq    %r9, %r8                /* r8  = &A[i][0]                  */
        movq    %r14, %r10              /* k = nk                          */

.L_k32:
        vbroadcastsd (%r8), %ymm8               /* a = A[i][k]             */
        vfmadd231pd 0(%rcx),   %ymm8, %ymm0     /* acc += a * B[k][j..]    */
        vfmadd231pd 32(%rcx),  %ymm8, %ymm1
        vfmadd231pd 64(%rcx),  %ymm8, %ymm2
        vfmadd231pd 96(%rcx),  %ymm8, %ymm3
        vfmadd231pd 128(%rcx), %ymm8, %ymm4
        vfmadd231pd 160(%rcx), %ymm8, %ymm5
        vfmadd231pd 192(%rcx), %ymm8, %ymm6
        vfmadd231pd 224(%rcx), %ymm8, %ymm7
        addq    $8, %r8                 /* &A[i][k+1]                      */
        addq    %r11, %rcx              /* &B[k+1][j]                      */
        decq    %r10
        jnz     .L_k32

        vmovupd %ymm0, (%rsi)           /* tmp[i][j .. j+31]               */
        vmovupd %ymm1, 32(%rsi)
        vmovupd %ymm2, 64(%rsi)
        vmovupd %ymm3, 96(%rsi)
        vmovupd %ymm4, 128(%rsi)
        vmovupd %ymm5, 160(%rsi)
        vmovupd %ymm6, 192(%rsi)
        vmovupd %ymm7, 224(%rsi)
        addq    $32, %rdx
        addq    $256, %rsi
        jmp     .L_j1

.L_j1_v4:                               /* ---- 4 j-elements : 1 accumulator */
        cmpq    $4, %rdi
        jl      .L_j1_scalar

        vpxor   %ymm0, %ymm0, %ymm0
        movq    56(%rsp), %rcx
        leaq    (%rcx,%rdx,8), %rcx     /* &B[0][j]                       */
        movq    %r9, %r8
        movq    %r14, %r10

.L_k4:
        vbroadcastsd (%r8), %ymm8
        vfmadd231pd (%rcx), %ymm8, %ymm0
        addq    $8, %r8
        addq    %r11, %rcx
        decq    %r10
        jnz     .L_k4

        vmovupd %ymm0, (%rsi)
        addq    $4, %rdx
        addq    $32, %rsi
        jmp     .L_j1

.L_j1_scalar:                           /* ---- <= 3 remaining j-elements   */
        testq   %rdi, %rdi
        jle     .L_i1_next

.L_js1:
        vxorpd  %xmm0, %xmm0, %xmm0     /* acc = 0                        */
        movq    56(%rsp), %rcx
        leaq    (%rcx,%rdx,8), %rcx     /* &B[0][j]                       */
        movq    %r9, %r8
        movq    %r14, %r10

.L_ks1:
        vmovsd  (%r8), %xmm8
        vfmadd231sd (%rcx), %xmm8, %xmm0        /* acc += A[i][k]*B[k][j] */
        addq    $8, %r8
        addq    %r11, %rcx
        decq    %r10
        jnz     .L_ks1

        vmovsd  %xmm0, (%rsi)           /* tmp[i][j] = acc                */
        addq    $1, %rdx
        addq    $8, %rsi
        cmpq    %r13, %rdx
        jl      .L_js1

.L_i1_next:
        incq    %rax
        jmp     .L_i1

        /* ==================================================================
         * Phase 2 :  D = beta*D + alpha*(tmp*C)
         * ================================================================== */
.L_phase2:
        xorq    %rax, %rax              /* i = 0                           */

.L_i2:
        cmpq    %r12, %rax
        jge     .L_done

        movq    %rax, %rdi
        imulq   %r13, %rdi
        leaq    (%rbx,%rdi,8), %rsi     /* rsi = &tmp[i][0]                */
        movq    %rax, %rdi
        imulq   %r15, %rdi
        movq    72(%rsp), %r9           /* D                               */
        leaq    (%r9,%rdi,8), %r9       /* r9  = &D[i][0]                  */

        movq    %r15, %r11
        shlq    $3, %r11                /* r11 = nl*8  (row stride C)      */
        xorq    %rdx, %rdx              /* l = 0                           */

.L_l2:                                  /* dispatch on remaining width     */
        movq    %r15, %rdi              /* rem = nl - l                    */
        subq    %rdx, %rdi
        cmpq    $32, %rdi
        jl      .L_l2_v4

        /* ---- 32 l-elements : 8 accumulators over j ---- */
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3
        vpxor   %ymm4, %ymm4, %ymm4
        vpxor   %ymm5, %ymm5, %ymm5
        vpxor   %ymm6, %ymm6, %ymm6
        vpxor   %ymm7, %ymm7, %ymm7
        vbroadcastsd %xmm14, %ymm9      /* ymm9 = beta                     */

        movq    64(%rsp), %rcx          /* C                               */
        leaq    (%rcx,%rdx,8), %rcx     /* rcx = &C[0][l]                  */
        movq    %rsi, %r8               /* r8  = &tmp[i][0]                */
        movq    %r13, %r10              /* j = nj                          */

.L_jk32:
        vmovsd  (%r8), %xmm10
        vmulsd  %xmm15, %xmm10, %xmm10          /* t = alpha*tmp[i][j]    */
        vbroadcastsd %xmm10, %ymm8
        vfmadd231pd 0(%rcx),   %ymm8, %ymm0     /* acc += t * C[j][l..]   */
        vfmadd231pd 32(%rcx),  %ymm8, %ymm1
        vfmadd231pd 64(%rcx),  %ymm8, %ymm2
        vfmadd231pd 96(%rcx),  %ymm8, %ymm3
        vfmadd231pd 128(%rcx), %ymm8, %ymm4
        vfmadd231pd 160(%rcx), %ymm8, %ymm5
        vfmadd231pd 192(%rcx), %ymm8, %ymm6
        vfmadd231pd 224(%rcx), %ymm8, %ymm7
        addq    $8, %r8
        addq    %r11, %rcx
        decq    %r10
        jnz     .L_jk32

        leaq    (%r9,%rdx,8), %r8       /* &D[i][l]                        */
        vfmadd231pd 0(%r8),   %ymm9, %ymm0      /* acc += beta * D[i][l..]*/
        vfmadd231pd 32(%r8),  %ymm9, %ymm1
        vfmadd231pd 64(%r8),  %ymm9, %ymm2
        vfmadd231pd 96(%r8),  %ymm9, %ymm3
        vfmadd231pd 128(%r8), %ymm9, %ymm4
        vfmadd231pd 160(%r8), %ymm9, %ymm5
        vfmadd231pd 192(%r8), %ymm9, %ymm6
        vfmadd231pd 224(%r8), %ymm9, %ymm7
        vmovupd %ymm0, 0(%r8)           /* store new D[i][l..l+31]         */
        vmovupd %ymm1, 32(%r8)
        vmovupd %ymm2, 64(%r8)
        vmovupd %ymm3, 96(%r8)
        vmovupd %ymm4, 128(%r8)
        vmovupd %ymm5, 160(%r8)
        vmovupd %ymm6, 192(%r8)
        vmovupd %ymm7, 224(%r8)
        addq    $32, %rdx
        jmp     .L_l2

.L_l2_v4:                               /* ---- 4 l-elements : 1 accumulator */
        cmpq    $4, %rdi
        jl      .L_l2_scalar

        vpxor   %ymm0, %ymm0, %ymm0
        vbroadcastsd %xmm14, %ymm9
        movq    64(%rsp), %rcx
        leaq    (%rcx,%rdx,8), %rcx
        movq    %rsi, %r8
        movq    %r13, %r10

.L_jk4:
        vmovsd  (%r8), %xmm10
        vmulsd  %xmm15, %xmm10, %xmm10
        vbroadcastsd %xmm10, %ymm8
        vfmadd231pd (%rcx), %ymm8, %ymm0
        addq    $8, %r8
        addq    %r11, %rcx
        decq    %r10
        jnz     .L_jk4

        leaq    (%r9,%rdx,8), %r8
        vfmadd231pd (%r8), %ymm9, %ymm0
        vmovupd %ymm0, (%r8)
        addq    $4, %rdx
        jmp     .L_l2

.L_l2_scalar:                           /* ---- <= 3 remaining l-columns    */
        testq   %rdi, %rdi
        jle     .L_i2_next

.L_ls2:
        vxorpd  %xmm0, %xmm0, %xmm0     /* acc = 0                         */
        movq    64(%rsp), %rcx
        leaq    (%rcx,%rdx,8), %rcx     /* &C[0][l]                        */
        movq    %rsi, %r8
        movq    %r13, %r10

.L_js2:
        vmovsd  (%r8), %xmm10
        vfmadd231sd (%rcx), %xmm10, %xmm0       /* acc += tmp[i][j]*C[j][l] */
        addq    $8, %r8
        addq    %r11, %rcx
        decq    %r10
        jnz     .L_js2

        vmulsd  %xmm15, %xmm0, %xmm0            /* alpha * acc            */
        leaq    (%r9,%rdx,8), %r8
        vfmadd231sd (%r8), %xmm14, %xmm0        /* + beta * D[i][l]       */
        vmovsd  %xmm0, (%r8)
        incq    %rdx
        cmpq    %r15, %rdx
        jl      .L_ls2

.L_i2_next:
        incq    %rax
        jmp     .L_i2

        /* ================================================================== */
.L_done:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
