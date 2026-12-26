# ---------------------------------------------------------------------------
#  mm2  --  D = beta * D + (alpha * A * B) * C
#
#  void mm2(long ni, long nj, long nk, long nl,
#           double alpha, double beta,
#           double *tmp, const double *A, const double *B,
#           const double *C, double *D);
#
#  Row-major layout:
#      A : ni x nk   B : nk x nj   tmp : ni x nj
#      C : nj x nl   D : ni x nl
#
#  Algorithm
#      1) tmp = A * B      (row of tmp is cleared, then rank-1 updates
#                           trow[j] += A[i,k] * B[k,j]  for k = 0..nk-1)
#      2) tmp *= alpha
#      3) D   = beta * D
#      4) D  += tmp * C    (rank-1 updates  drow[l] += tmp[i,j] * C[j,l])
#
#  Every inner loop works on 4 doubles with 256-bit AVX instructions and is
#  finished off with a scalar tail loop, so all sizes are supported.
#  Only SSE2/AVX register forms are used (loads/stores are unaligned), no
#  FMA and no AVX-512.  No other function is called.
# ---------------------------------------------------------------------------

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $88, %rsp

        # ---- save the arguments in the local frame ---------------------
        movq    %rdi, -48(%rbp)                 # ni
        movq    %rsi, -56(%rbp)                 # nj
        movq    %rdx, -64(%rbp)                 # nk
        movq    %rcx, -72(%rbp)                 # nl
        movq    %r8,  -80(%rbp)                 # tmp
        movq    %r9,  -88(%rbp)                 # A
        movq    16(%rbp), %rax
        movq    %rax, -96(%rbp)                 # B
        movq    24(%rbp), %rax
        movq    %rax, -104(%rbp)                # C
        movq    32(%rbp), %rax
        movq    %rax, -112(%rbp)                # D
        vmovsd  %xmm0, -120(%rbp)               # alpha
        vmovsd  %xmm1, -128(%rbp)               # beta


        # =================================================================
        #  Phase 1:  tmp = A * B   (row by row)
        # =================================================================
        xorq    %r12, %r12                      # i = 0
.L1_i:
        cmpq    -48(%rbp), %r12
        jge     .L1_end

        movq    %r12, %rax
        imulq   -56(%rbp), %rax                 # i*nj
        movq    -80(%rbp), %r14
        leaq    (%r14,%rax,8), %r14             # trow = tmp + i*nj

        movq    %r12, %rax
        imulq   -64(%rbp), %rax                 # i*nk
        movq    -88(%rbp), %r15
        leaq    (%r15,%rax,8), %r15             # arow = A + i*nk

        # ---- clear the destination row --------------------------------
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r14, %r8
        movq    -56(%rbp), %rcx                 # nj
.L1_zero:
        cmpq    $4, %rcx
        jb      .L1_zero_t
        vmovupd %ymm0, (%r8)
        addq    $32, %r8
        subq    $4, %rcx
        jmp     .L1_zero
.L1_zero_t:
        testq   %rcx, %rcx
        jz      .L1_zero_d
        vmovsd  %xmm0, (%r8)
        addq    $8, %r8
        decq    %rcx
        jmp     .L1_zero_t
.L1_zero_d:

        # ---- accumulate over k ----------------------------------------
        xorq    %rbx, %rbx                      # k = 0
        movq    -96(%rbp), %rdx                 # walks over rows of B
.L1_k:
        cmpq    -64(%rbp), %rbx
        jge     .L1_k_end

        vbroadcastsd (%r15,%rbx,8), %ymm3       # a = A[i,k]

        movq    %r14, %r8                       # destination cursor
        movq    %rdx, %r10                      # B row cursor
        movq    -56(%rbp), %rcx                 # nj
.L1_j:
        cmpq    $4, %rcx
        jb      .L1_j_t
        vmovupd (%r10), %ymm5                   # B[k,j]
        vmulpd  %ymm3, %ymm5, %ymm5             # a * B[k,j]
        vmovupd (%r8), %ymm4                    # trow[j]
        vaddpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%r8)
        addq    $32, %r8
        addq    $32, %r10
        subq    $4, %rcx
        jmp     .L1_j
.L1_j_t:
        testq   %rcx, %rcx
        jz      .L1_j_d
        vmovsd  (%r10), %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5
        vmovsd  (%r8), %xmm4
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%r8)
        addq    $8, %r8
        addq    $8, %r10
        decq    %rcx
        jmp     .L1_j_t
.L1_j_d:

        movq    -56(%rbp), %rax
        leaq    (%rdx,%rax,8), %rdx             # next row of B
        incq    %rbx
        jmp     .L1_k
.L1_k_end:

        # ---- scale the row by alpha -----------------------------------
        vbroadcastsd -120(%rbp), %ymm2          # alpha
        movq    %r14, %r8
        movq    -56(%rbp), %rcx
.L1_alpha:
        cmpq    $4, %rcx
        jb      .L1_alpha_t
        vmovupd (%r8), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vmovupd %ymm4, (%r8)
        addq    $32, %r8
        subq    $4, %rcx
        jmp     .L1_alpha
.L1_alpha_t:
        testq   %rcx, %rcx
        jz      .L1_alpha_d
        vmovsd  (%r8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vmovsd  %xmm4, (%r8)
        addq    $8, %r8
        decq    %rcx
        jmp     .L1_alpha_t
.L1_alpha_d:

        incq    %r12
        jmp     .L1_i
.L1_end:


        # =================================================================
        #  Phase 2:  D = beta * D + tmp * C
        # =================================================================
        xorq    %r12, %r12                      # i = 0
.L2_i:
        cmpq    -48(%rbp), %r12
        jge     .L2_end

        movq    %r12, %rax
        imulq   -56(%rbp), %rax                 # i*nj
        movq    -80(%rbp), %r14
        leaq    (%r14,%rax,8), %r14             # trow = tmp + i*nj

        movq    %r12, %rax
        imulq   -72(%rbp), %rax                 # i*nl
        movq    -112(%rbp), %r15
        leaq    (%r15,%rax,8), %r15             # drow = D + i*nl

        # ---- drow *= beta --------------------------------------------
        vbroadcastsd -128(%rbp), %ymm2          # beta
        movq    %r15, %r8
        movq    -72(%rbp), %rcx                 # nl
.L2_beta:
        cmpq    $4, %rcx
        jb      .L2_beta_t
        vmovupd (%r8), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vmovupd %ymm4, (%r8)
        addq    $32, %r8
        subq    $4, %rcx
        jmp     .L2_beta
.L2_beta_t:
        testq   %rcx, %rcx
        jz      .L2_beta_d
        vmovsd  (%r8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vmovsd  %xmm4, (%r8)
        addq    $8, %r8
        decq    %rcx
        jmp     .L2_beta_t
.L2_beta_d:

        # ---- accumulate over j ----------------------------------------
        xorq    %rbx, %rbx                      # j = 0
        movq    -104(%rbp), %rdx                # walks over rows of C
.L2_j:
        cmpq    -56(%rbp), %rbx
        jge     .L2_j_end

        vbroadcastsd (%r14,%rbx,8), %ymm3       # t = tmp[i,j] (= alpha*A*B)

        movq    %r15, %r8                       # destination cursor
        movq    %rdx, %r10                      # C row cursor
        movq    -72(%rbp), %rcx                 # nl
.L2_l:
        cmpq    $4, %rcx
        jb      .L2_l_t
        vmovupd (%r10), %ymm5                   # C[j,l]
        vmulpd  %ymm3, %ymm5, %ymm5             # t * C[j,l]
        vmovupd (%r8), %ymm4                    # drow[l]
        vaddpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%r8)
        addq    $32, %r8
        addq    $32, %r10
        subq    $4, %rcx
        jmp     .L2_l
.L2_l_t:
        testq   %rcx, %rcx
        jz      .L2_l_d
        vmovsd  (%r10), %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5
        vmovsd  (%r8), %xmm4
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%r8)
        addq    $8, %r8
        addq    $8, %r10
        decq    %rcx
        jmp     .L2_l_t
.L2_l_d:

        movq    -72(%rbp), %rax
        leaq    (%rdx,%rax,8), %rdx             # next row of C
        incq    %rbx
        jmp     .L2_j
.L2_j_end:

        incq    %r12
        jmp     .L2_i
.L2_end:

        # ---- epilogue -------------------------------------------------
        vzeroupper
        addq    $88, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
