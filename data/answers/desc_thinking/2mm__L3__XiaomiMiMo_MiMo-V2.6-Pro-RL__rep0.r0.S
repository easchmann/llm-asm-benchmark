# =========================================================================
#  mm2 :  D = beta*D + alpha * ((A * B) * C)
#
#  void mm2(long ni, long nj, long nk, long nl,
#           double alpha, double beta, double *tmp,
#           const double *A, const double *B,
#           const double *C, double *D);
#
#  Row major:  A: ni x nk,  B: nk x nj,  C: nj x nl,
#              D: ni x nl,  tmp: ni x nj (scratch).
# =========================================================================

        .text
        .p2align 4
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
        subq    $112, %rsp

        # ----- keep the arguments in the frame --------------------------
        movq    %rdi, -8(%rbp)          # ni
        movq    %rsi, -16(%rbp)         # nj
        movq    %rdx, -24(%rbp)         # nk
        movq    %rcx, -32(%rbp)         # nl
        movq    %r8,  -40(%rbp)         # tmp
        movq    %r9,  -48(%rbp)         # A
        movq    16(%rbp), %rax
        movq    %rax, -56(%rbp)         # B
        movq    24(%rbp), %rax
        movq    %rax, -64(%rbp)         # C
        movq    32(%rbp), %rax
        movq    %rax, -72(%rbp)         # D
        movsd   %xmm0, -80(%rbp)        # alpha
        movsd   %xmm1, -88(%rbp)        # beta

        # =================================================================
        # Phase 1 :  tmp(i,j) = alpha * sum_k A(i,k)*B(k,j)
        #   r12 = ni, r13 = nj, r14 = nk, rbx = 8*nj (stride of B and tmp)
        #   r15 = ii (first row of block), r11 = iend, rsi = 8*jj
        # =================================================================
        movq    -8(%rbp), %r12
        movq    -16(%rbp), %r13
        movq    -24(%rbp), %r14
        movq    %r13, %rbx
        salq    $3, %rbx
        xorq    %r15, %r15

.Lp1_ii:
        leaq    4(%r15), %r11
        cmpq    %r12, %r11
        cmovgq  %r12, %r11              # iend = min(ii+4, ni)
        xorq    %rsi, %rsi              # column cursor

        # ---------------- 16 columns -----------------------------------
.Lp1_j16:
        movq    %rbx, %rax
        subq    %rsi, %rax
        cmpq    $128, %rax
        jl      .Lp1_j8
        movq    %r15, %r10              # i = ii
.Lp1_i16:
        movq    %r10, %rax
        imulq   %r14, %rax              # i*nk
        movq    -48(%rbp), %rcx
        leaq    (%rcx,%rax,8), %r8      # A + i*(8*nk)
        movq    %r10, %rax
        imulq   %rbx, %rax              # i*(8*nj)
        addq    -40(%rbp), %rax
        leaq    (%rax,%rsi), %rdi       # &tmp[i][jj]
        movq    -56(%rbp), %rax
        leaq    (%rax,%rsi), %rdx       # &B[0][jj]
        movq    %r14, %rcx              # k counter
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
.Lp1_k16:
        vbroadcastsd (%r8), %ymm4       # a = A[i][k]
        addq    $8, %r8
        vmovupd (%rdx), %ymm5
        vmovupd 32(%rdx), %ymm6
        vmovupd 64(%rdx), %ymm7
        vmovupd 96(%rdx), %ymm8
        addq    %rbx, %rdx
        vmulpd  %ymm4, %ymm5, %ymm5
        vmulpd  %ymm4, %ymm6, %ymm6
        vmulpd  %ymm4, %ymm7, %ymm7
        vmulpd  %ymm4, %ymm8, %ymm8
        vaddpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm1, %ymm1
        vaddpd  %ymm7, %ymm2, %ymm2
        vaddpd  %ymm8, %ymm3, %ymm3
        decq    %rcx
        jnz     .Lp1_k16
        vbroadcastsd -80(%rbp), %ymm4   # alpha
        vmulpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm4, %ymm1, %ymm1
        vmulpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm0, (%rdi)
        vmovupd %ymm1, 32(%rdi)
        vmovupd %ymm2, 64(%rdi)
        vmovupd %ymm3, 96(%rdi)
        incq    %r10
        cmpq    %r11, %r10
        jl      .Lp1_i16
        addq    $128, %rsi
        jmp     .Lp1_j16

        # ---------------- 8 columns ------------------------------------
.Lp1_j8:
        movq    %rbx, %rax
        subq    %rsi, %rax
        cmpq    $64, %rax
        jl      .Lp1_j4
        movq    %r15, %r10
.Lp1_i8:
        movq    %r10, %rax
        imulq   %r14, %rax
        movq    -48(%rbp), %rcx
        leaq    (%rcx,%rax,8), %r8
        movq    %r10, %rax
        imulq   %rbx, %rax
        addq    -40(%rbp), %rax
        leaq    (%rax,%rsi), %rdi
        movq    -56(%rbp), %rax
        leaq    (%rax,%rsi), %rdx
        movq    %r14, %rcx
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
.Lp1_k8:
        vbroadcastsd (%r8), %ymm4
        addq    $8, %r8
        vmovupd (%rdx), %ymm5
        vmovupd 32(%rdx), %ymm6
        addq    %rbx, %rdx
        vmulpd  %ymm4, %ymm5, %ymm5
        vmulpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm1, %ymm1
        decq    %rcx
        jnz     .Lp1_k8
        vbroadcastsd -80(%rbp), %ymm4
        vmulpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm4, %ymm1, %ymm1
        vmovupd %ymm0, (%rdi)
        vmovupd %ymm1, 32(%rdi)
        incq    %r10
        cmpq    %r11, %r10
        jl      .Lp1_i8
        addq    $64, %rsi

        # ---------------- 4 columns ------------------------------------
.Lp1_j4:
        movq    %rbx, %rax
        subq    %rsi, %rax
        cmpq    $32, %rax
        jl      .Lp1_j1
        movq    %r15, %r10
.Lp1_i4:
        movq    %r10, %rax
        imulq   %r14, %rax
        movq    -48(%rbp), %rcx
        leaq    (%rcx,%rax,8), %r8
        movq    %r10, %rax
        imulq   %rbx, %rax
        addq    -40(%rbp), %rax
        leaq    (%rax,%rsi), %rdi
        movq    -56(%rbp), %rax
        leaq    (%rax,%rsi), %rdx
        movq    %r14, %rcx
        vxorpd  %ymm0, %ymm0, %ymm0
.Lp1_k4:
        vbroadcastsd (%r8), %ymm4
        addq    $8, %r8
        vmovupd (%rdx), %ymm5
        addq    %rbx, %rdx
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        decq    %rcx
        jnz     .Lp1_k4
        vbroadcastsd -80(%rbp), %ymm4
        vmulpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        incq    %r10
        cmpq    %r11, %r10
        jl      .Lp1_i4
        addq    $32, %rsi

        # ---------------- 1..3 remaining columns (scalar) ---------------
.Lp1_j1:
        movq    %rbx, %rax
        subq    %rsi, %rax
        jz      .Lp1_nextii
.Lp1_col:
        movq    %r15, %r10              # i = ii
.Lp1_col_i:
        movq    %r10, %rax
        imulq   %r14, %rax
        movq    -48(%rbp), %rdx
        leaq    (%rdx,%rax,8), %rdx     # &A[i][0]
        movq    -56(%rbp), %rdi
        addq    %rsi, %rdi              # &B[0][j]
        movq    %r10, %rax
        imulq   %rbx, %rax
        addq    -40(%rbp), %rax
        addq    %rsi, %rax              # &tmp[i][j]
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm2, %xmm2, %xmm2
        movq    %r14, %r8               # k counter
        testq   $1, %r8
        je      .Lp1_ds
        vmovsd  (%rdx), %xmm1
        vmulsd  (%rdi), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rdx
        addq    %rbx, %rdi
        subq    $1, %r8
.Lp1_ds:
        shrq    $1, %r8
        testq   %r8, %r8
        je      .Lp1_dd
.Lp1_dloop:
        vmovsd  (%rdx), %xmm1
        vmulsd  (%rdi), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  8(%rdx), %xmm3
        vmulsd  8(%rdi), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $16, %rdx
        leaq    (%rdi,%rbx,2), %rdi
        decq    %r8
        jnz     .Lp1_dloop
.Lp1_dd:
        vaddsd  %xmm2, %xmm0, %xmm0
        vmulsd  -80(%rbp), %xmm0, %xmm0
        vmovsd  %xmm0, (%rax)
        incq    %r10
        cmpq    %r11, %r10
        jl      .Lp1_col_i
        addq    $8, %rsi
        cmpq    %rbx, %rsi
        jb      .Lp1_col

.Lp1_nextii:
        addq    $4, %r15
        cmpq    %r12, %r15
        jl      .Lp1_ii

        # =================================================================
        # Phase 2 :  D(i,l) = beta*D(i,l) + sum_j tmp(i,j)*C(j,l)
        #   r12 = ni, r13 = nj, r15 = nl, rbx = 8*nl (stride of C and D)
        #   r14 = ii, rsi = 8*l0
        # =================================================================
        movq    -8(%rbp), %r12
        movq    -16(%rbp), %r13
        movq    -32(%rbp), %r15
        movq    %r15, %rbx
        salq    $3, %rbx
        movq    %r13, %rax
        salq    $3, %rax
        movq    %rax, -104(%rbp)        # 8*nj (stride of tmp rows)
        xorq    %r14, %r14

.Lp2_ii:
        leaq    4(%r14), %rax
        cmpq    %r12, %rax
        cmovgq  %r12, %rax
        movq    %rax, -96(%rbp)         # iend
        subq    %r14, %rax              # number of rows in block
        cmpq    $4, %rax
        jne     .Lp2_rows1

        # ---------------- 4 rows x 4 columns ---------------------------
        xorq    %rsi, %rsi
.Lp2_l4:
        movq    %rbx, %rax
        subq    %rsi, %rax
        cmpq    $32, %rax
        jl      .Lp2_ltail
        movq    -104(%rbp), %r9         # 8*nj
        movq    %r14, %rax
        imulq   %r9, %rax
        addq    -40(%rbp), %rax         # tmp row ii
        movq    %rax, %rdx
        addq    %r9, %rdx               # tmp row ii+1
        movq    %rdx, %r8
        addq    %r9, %r8                # tmp row ii+2
        movq    %r8, %r10
        addq    %r9, %r10               # tmp row ii+3
        movq    %r14, %r11
        imulq   %rbx, %r11
        addq    -72(%rbp), %r11
        addq    %rsi, %r11              # &D[ii][l0]
        movq    -64(%rbp), %rdi
        addq    %rsi, %rdi              # &C[0][l0]
        vbroadcastsd -88(%rbp), %ymm6   # beta
        vmovupd (%r11), %ymm0
        vmovupd (%r11,%rbx), %ymm1
        vmovupd (%r11,%rbx,2), %ymm2
        leaq    (%r11,%rbx,2), %r9
        vmovupd (%r9,%rbx), %ymm3
        vmulpd  %ymm6, %ymm0, %ymm0
        vmulpd  %ymm6, %ymm1, %ymm1
        vmulpd  %ymm6, %ymm2, %ymm2
        vmulpd  %ymm6, %ymm3, %ymm3
        xorq    %rcx, %rcx              # j
.Lp2_k4:
        vmovupd (%rdi), %ymm4           # C[j][l0..l0+4)
        vbroadcastsd (%rax,%rcx,8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vbroadcastsd (%rdx,%rcx,8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vbroadcastsd (%r8,%rcx,8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vbroadcastsd (%r10,%rcx,8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    %rbx, %rdi
        incq    %rcx
        cmpq    %r13, %rcx
        jl      .Lp2_k4
        vmovupd %ymm0, (%r11)
        vmovupd %ymm1, (%r11,%rbx)
        vmovupd %ymm2, (%r11,%rbx,2)
        leaq    (%r11,%rbx,2), %r9
        vmovupd %ymm3, (%r9,%rbx)
        addq    $32, %rsi
        jmp     .Lp2_l4

        # ---------------- tail block with 1..3 rows --------------------
.Lp2_rows1:
        movq    %r14, %r10              # i = ii
.Lp2_r1_i:
        xorq    %rsi, %rsi
.Lp2_r1_l:
        movq    %rbx, %rax
        subq    %rsi, %rax
        cmpq    $32, %rax
        jl      .Lp2_r1_inext
        movq    -104(%rbp), %rdx
        imulq   %r10, %rdx
        addq    -40(%rbp), %rdx         # &tmp[i][0]
        movq    %r10, %r8
        imulq   %rbx, %r8
        addq    -72(%rbp), %r8
        addq    %rsi, %r8               # &D[i][l0]
        movq    -64(%rbp), %rdi
        addq    %rsi, %rdi              # &C[0][l0]
        vbroadcastsd -88(%rbp), %ymm6
        vmovupd (%r8), %ymm0
        vmulpd  %ymm6, %ymm0, %ymm0
        xorq    %rcx, %rcx
.Lp2_r1_k:
        vmovupd (%rdi), %ymm4
        vbroadcastsd (%rdx,%rcx,8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        addq    %rbx, %rdi
        incq    %rcx
        cmpq    %r13, %rcx
        jl      .Lp2_r1_k
        vmovupd %ymm0, (%r8)
        addq    $32, %rsi
        jmp     .Lp2_r1_l
.Lp2_r1_inext:
        incq    %r10
        cmpq    -96(%rbp), %r10
        jl      .Lp2_r1_i

        # ---------------- 1..3 remaining columns of l ------------------
.Lp2_ltail:
        movq    %rbx, %rsi
        andq    $-32, %rsi              # 8*(nl & ~3)
.Lp2_lt_col:
        cmpq    %rbx, %rsi
        jae     .Lp2_nextii
        movq    %r14, %r10              # i = ii
.Lp2_lt_i:
        movq    %r10, %rax
        imulq   %rbx, %rax
        movq    -72(%rbp), %rdx
        addq    %rax, %rdx
        addq    %rsi, %rdx              # &D[i][l]
        vmovsd  (%rdx), %xmm0
        vmulsd  -88(%rbp), %xmm0, %xmm0
        movq    -104(%rbp), %rax
        imulq   %r10, %rax
        addq    -40(%rbp), %rax         # &tmp[i][0]
        movq    -64(%rbp), %r8
        addq    %rsi, %r8               # &C[0][l]
        xorq    %rcx, %rcx
.Lp2_lt_j:
        vmovsd  (%rax,%rcx,8), %xmm1
        vmulsd  (%r8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    %rbx, %r8
        incq    %rcx
        cmpq    %r13, %rcx
        jl      .Lp2_lt_j
        vmovsd  %xmm0, (%rdx)
        incq    %r10
        cmpq    -96(%rbp), %r10
        jl      .Lp2_lt_i
        addq    $8, %rsi
        jmp     .Lp2_lt_col

.Lp2_nextii:
        addq    $4, %r14
        cmpq    %r12, %r14
        jl      .Lp2_ii

        vzeroupper
        addq    $112, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
