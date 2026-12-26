# mm2(long ni, long nj, long nk, long nl,
#     double alpha, double beta,
#     double *tmp, const double *A, const double *B, const double *C, double *D)
#
#   tmp : ni x nj
#   A   : ni x nk
#   B   : nk x nj
#   C   : nj x nl
#   D   : ni x nl        all row-major, D is input/output
#
#   tmp(i,:) = alpha * (A(i,:) * B)
#   D(i,:)   = beta * D(i,:) + tmp(i,:) * C
#
# Implementation notes
#   * The rows are processed in blocks of 8 so that one row of B (resp. C)
#     is fetched from memory once and then reused from L1 for the remaining
#     rows of the block.
#   * The inner kernels are AVX (256 bit) vectorised, with 4-wide and scalar
#     clean-up code for sizes that are not multiples of 8.
#   * Every element-wise operation is performed in the same order as the C
#     code, so the result is bit identical.

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $48, %rsp

        # register arguments
        #   %rdi = ni   %rsi = nj   %rdx = nk   %rcx = nl
        #   %xmm0 = alpha    %xmm1 = beta
        #   %r8 = tmp        %r9 = A
        # stack arguments (after 6 pushes + 48 bytes of locals)
        #   96(%rsp) = B   104(%rsp) = C   112(%rsp) = D
        # locals
        #   32(%rsp) = tmp base       40(%rsp) = rows left in current sweep

        movq    %rdi, %r12            # ni
        movq    %rsi, %r13            # nj
        movq    %rdx, %r14            # nk
        movq    %rcx, %r15            # nl
        movq    %r8, 32(%rsp)         # tmp
        vmovapd %xmm0, %xmm14         # alpha
        vmovapd %xmm1, %xmm15         # beta

        # ---------------------------------------------------------------
        # tmp(i,:) = alpha * (A(i,:) * B)
        # ---------------------------------------------------------------
        movq    %r8, %rdi             # tmp base of current i-block
        movq    %r9, %rsi             # A   base of current i-block
        movq    %r12, 40(%rsp)        # rows left

.L1_block:
        movq    40(%rsp), %r11        # rows in this block = min(8, rows left)
        cmpq    $8, %r11
        jle     .L1_rows
        movq    $8, %r11
.L1_rows:

        # ---- zero the tmp rows of this block -------------------------
        vxorpd  %ymm2, %ymm2, %ymm2
        movq    %rdi, %rbx
        movq    %r11, %rcx
.L1_zrow:
        movq    %r13, %rdx
        .p2align 4
.L1_z8:
        cmpq    $8, %rdx
        jb      .L1_z4
        vmovupd %ymm2, (%rbx)
        vmovupd %ymm2, 32(%rbx)
        addq    $64, %rbx
        subq    $8, %rdx
        jmp     .L1_z8
.L1_z4:
        cmpq    $4, %rdx
        jb      .L1_zs
        vmovupd %ymm2, (%rbx)
        addq    $32, %rbx
        subq    $4, %rdx
.L1_zs:
        testq   %rdx, %rdx
        jz      .L1_znext
.L1_zsloop:
        vmovsd  %xmm2, (%rbx)
        addq    $8, %rbx
        subq    $1, %rdx
        jnz     .L1_zsloop
.L1_znext:
        subq    $1, %rcx
        jnz     .L1_zrow

        # ---- k loop: rank-1 updates of the tmp rows ------------------
        movq    96(%rsp), %r8         # B row pointer
        movq    %rsi, %r9             # pointer to A[ib][k]
        movq    %r14, %rax            # k counter = nk
        .p2align 4
.L1_k:
        movq    %rdi, %rbp            # tmp row pointer
        movq    %r9, %rbx             # A row pointer (column k)
        movq    %r11, %rcx            # rows in block
.L1_r:
        vmovsd  (%rbx), %xmm3         # A[i][k]
        vmulsd  %xmm14, %xmm3, %xmm3  # a = alpha * A[i][k]
        vbroadcastsd %xmm3, %ymm4
        movq    %r8, %r10             # B row source
        movq    %r13, %rdx            # n = nj

        # axpy: tmp row += a * B row
        .p2align 4
.L1_ax8:
        cmpq    $8, %rdx
        jb      .L1_ax4
        vmovupd (%r10), %ymm0
        vmovupd 32(%r10), %ymm1
        vmovupd (%rbp), %ymm2
        vmovupd 32(%rbp), %ymm6
        vmulpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm4, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm1, %ymm1
        vmovupd %ymm0, (%rbp)
        vmovupd %ymm1, 32(%rbp)
        addq    $64, %r10
        addq    $64, %rbp
        subq    $8, %rdx
        jmp     .L1_ax8
.L1_ax4:
        cmpq    $4, %rdx
        jb      .L1_axs
        vmovupd (%r10), %ymm0
        vmovupd (%rbp), %ymm2
        vmulpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%rbp)
        addq    $32, %r10
        addq    $32, %rbp
        subq    $4, %rdx
.L1_axs:
        testq   %rdx, %rdx
        jz      .L1_axdone
.L1_axsloop:
        vmovsd  (%r10), %xmm0
        vmulsd  %xmm3, %xmm0, %xmm0
        vaddsd  (%rbp), %xmm0, %xmm0
        vmovsd  %xmm0, (%rbp)
        addq    $8, %r10
        addq    $8, %rbp
        subq    $1, %rdx
        jnz     .L1_axsloop
.L1_axdone:
        leaq    (%rbx,%r14,8), %rbx   # next A row
        subq    $1, %rcx
        jnz     .L1_r

        leaq    (%r8,%r13,8), %r8     # next B row
        addq    $8, %r9               # next A column
        subq    $1, %rax
        jnz     .L1_k

        # ---- next i-block -------------------------------------------
        movq    %r11, %rax
        imulq   %r13, %rax
        leaq    (%rdi,%rax,8), %rdi   # tmp_p += rows * nj * 8
        movq    %r11, %rax
        imulq   %r14, %rax
        leaq    (%rsi,%rax,8), %rsi   # A_p   += rows * nk * 8
        movq    40(%rsp), %rax
        subq    %r11, %rax
        movq    %rax, 40(%rsp)
        jnz     .L1_block

        # ---------------------------------------------------------------
        # D(i,:) = beta * D(i,:) + tmp(i,:) * C
        # ---------------------------------------------------------------
        movq    %r12, 40(%rsp)        # rows left = ni
        movq    32(%rsp), %rsi        # tmp base of current i-block
        movq    112(%rsp), %rdi       # D   base of current i-block
        vbroadcastsd %xmm15, %ymm5    # beta

.L2_block:
        movq    40(%rsp), %r11
        cmpq    $8, %r11
        jle     .L2_rows
        movq    $8, %r11
.L2_rows:

        # ---- scale the D rows of this block by beta ------------------
        movq    %rdi, %rbx
        movq    %r11, %rcx
.L2_srow:
        movq    %r15, %rdx
        .p2align 4
.L2_s8:
        cmpq    $8, %rdx
        jb      .L2_s4
        vmovupd (%rbx), %ymm0
        vmovupd 32(%rbx), %ymm1
        vmulpd  %ymm5, %ymm0, %ymm0
        vmulpd  %ymm5, %ymm1, %ymm1
        vmovupd %ymm0, (%rbx)
        vmovupd %ymm1, 32(%rbx)
        addq    $64, %rbx
        subq    $8, %rdx
        jmp     .L2_s8
.L2_s4:
        cmpq    $4, %rdx
        jb      .L2_ss
        vmovupd (%rbx), %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vmovupd %ymm0, (%rbx)
        addq    $32, %rbx
        subq    $4, %rdx
.L2_ss:
        testq   %rdx, %rdx
        jz      .L2_sdone
.L2_ssloop:
        vmovsd  (%rbx), %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rbx)
        addq    $8, %rbx
        subq    $1, %rdx
        jnz     .L2_ssloop
.L2_sdone:
        subq    $1, %rcx
        jnz     .L2_srow

        # ---- k loop: rank-1 updates of the D rows --------------------
        movq    104(%rsp), %r8        # C row pointer
        movq    %rsi, %r9             # pointer to tmp[ib][k]
        movq    %r13, %rax            # k counter = nj
        .p2align 4
.L2_k:
        movq    %rdi, %rbx            # D row pointer
        movq    %r9, %rbp             # tmp element pointer
        movq    %r11, %rcx            # rows in block
.L2_r:
        vmovsd  (%rbp), %xmm3         # tmp[i][k]
        vbroadcastsd %xmm3, %ymm4
        movq    %r8, %r10             # C row source
        movq    %r15, %rdx            # n = nl

        # axpy: D row += tmp[i][k] * C row
        .p2align 4
.L2_ax8:
        cmpq    $8, %rdx
        jb      .L2_ax4
        vmovupd (%r10), %ymm0
        vmovupd 32(%r10), %ymm1
        vmovupd (%rbx), %ymm2
        vmovupd 32(%rbx), %ymm6
        vmulpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm4, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm1, %ymm1
        vmovupd %ymm0, (%rbx)
        vmovupd %ymm1, 32(%rbx)
        addq    $64, %r10
        addq    $64, %rbx
        subq    $8, %rdx
        jmp     .L2_ax8
.L2_ax4:
        cmpq    $4, %rdx
        jb      .L2_axs
        vmovupd (%r10), %ymm0
        vmovupd (%rbx), %ymm2
        vmulpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%rbx)
        addq    $32, %r10
        addq    $32, %rbx
        subq    $4, %rdx
.L2_axs:
        testq   %rdx, %rdx
        jz      .L2_axdone
.L2_axsloop:
        vmovsd  (%r10), %xmm0
        vmulsd  %xmm3, %xmm0, %xmm0
        vaddsd  (%rbx), %xmm0, %xmm0
        vmovsd  %xmm0, (%rbx)
        addq    $8, %r10
        addq    $8, %rbx
        subq    $1, %rdx
        jnz     .L2_axsloop
.L2_axdone:
        leaq    (%rbp,%r13,8), %rbp   # next tmp column of this row
        subq    $1, %rcx
        jnz     .L2_r

        leaq    (%r8,%r15,8), %r8     # next C row
        addq    $8, %r9               # next tmp column
        subq    $1, %rax
        jnz     .L2_k

        # ---- next i-block -------------------------------------------
        movq    %r11, %rax
        imulq   %r15, %rax
        leaq    (%rdi,%rax,8), %rdi   # D_p   += rows * nl * 8
        movq    %r11, %rax
        imulq   %r13, %rax
        leaq    (%rsi,%rax,8), %rsi   # tmp_p += rows * nj * 8
        movq    40(%rsp), %rax
        subq    %r11, %rax
        movq    %rax, 40(%rsp)
        jnz     .L2_block

        vzeroupper
        addq    $48, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
