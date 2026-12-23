# ---------------------------------------------------------------------------
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
#   tmp[i][j] = alpha * ( sum_k A[i][k] * B[k][j] )        (row-major)
#   D[i][l]   = beta * D[i][l] + ( sum_j tmp[i][j] * C[j][l] )
#
# System V AMD64 ABI:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8  = tmp,  r9  = A
#   [rsp+8] = B, [rsp+16] = C, [rsp+24] = D
#
# The two stages are fused per row i: row i of tmp is built (and scaled by
# alpha) and then consumed to update row i of D.
#
# Phase 1 vectorises over j (contiguous in B and tmp), phase 2 vectorises over
# l (contiguous in C and D) while the reduction over j is kept in a register,
# so D is finally written as  beta*D + (sum of the products in increasing j),
# matching the stated formula exactly.  No FMA is used, only separate mul/add.
#
# Register use (persistent):
#   rbx = remaining rows of D (ni)
#   rdi = nj,  rdx = nk,  rcx = nl
#   rax = B base
#   r12 = A   + i*(8*nk)      (row base)
#   r13 = tmp + i*(8*nj)      (row base)
#   r14 = D   + i*(8*nl)      (row base)
#   r15 = C base
# Scratch: rsi (stream / row pointer), r8 (output pointer), r9 (inner index),
#          r10 (loop counter / pointer), r11 (loop counter)
# SIMD: ymm0 = alpha, ymm1 = beta, ymm2 = broadcast coefficient,
#       ymm3/ymm4 = data, ymm5 = accumulator.
# ---------------------------------------------------------------------------
        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        # ---- prologue -----------------------------------------------------
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # stack arguments moved by 5*8 = 40 bytes
        movq    %rdi, %rbx                  # rbx = ni
        movq    48(%rsp), %rax              # rax = B
        movq    56(%rsp), %r15              # r15 = C
        movq    64(%rsp), %r14              # r14 = D row base
        movq    %r8, %r13                   # r13 = tmp row base
        movq    %r9, %r12                   # r12 = A  row base
        movq    %rsi, %rdi                  # rdi = nj
        # rdx = nk, rcx = nl already in place

        vbroadcastsd %xmm0, %ymm0           # ymm0 = alpha
        vbroadcastsd %xmm1, %ymm1           # ymm1 = beta

.Lrow:
        ####################################################################
        # Phase 1 : tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
        ####################################################################
        movq    %rax, %rsi                  # stream pointer over B rows
        xorl    %r9d, %r9d                  # k = 0

        # ---- k = 0 : initialise the tmp row -----------------------------
        vbroadcastsd (%r12,%r9,8), %ymm2    # A[i][0]
        movq    %r13, %r8                   # dst = tmp[i][*]
        movq    %rdi, %r10
        shrq    $2, %r10                    # nj / 4
        movq    %rdi, %r11
        andq    $3, %r11                    # nj % 4
        testq   %r10, %r10
        je      .Lp1i_tail
.Lp1i_vec:
        vmovupd (%rsi), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm4
        vmovupd %ymm4, (%r8)
        addq    $32, %rsi
        addq    $32, %r8
        decq    %r10
        jne     .Lp1i_vec
.Lp1i_tail:
        testq   %r11, %r11
        je      .Lp1_knext
.Lp1i_sca:
        vmovsd  (%rsi), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm4
        vmovsd  %xmm4, (%r8)
        addq    $8, %rsi
        addq    $8, %r8
        decq    %r11
        jne     .Lp1i_sca

        # ---- k = 1 .. nk-1 : accumulate --------------------------------
.Lp1_knext:
        incq    %r9                         # k = k + 1
        cmpq    %rdx, %r9                   # k < nk ?
        jae     .Lalpha

.Lp1_acc:
        vbroadcastsd (%r12,%r9,8), %ymm2    # A[i][k]
        movq    %r13, %r8                   # dst = tmp[i][*]
        movq    %rdi, %r10
        shrq    $2, %r10
        movq    %rdi, %r11
        andq    $3, %r11
        testq   %r10, %r10
        je      .Lp1a_tail
.Lp1a_vec:
        vmovupd (%r8), %ymm3
        vmovupd (%rsi), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%r8)
        addq    $32, %rsi
        addq    $32, %r8
        decq    %r10
        jne     .Lp1a_vec
.Lp1a_tail:
        testq   %r11, %r11
        je      .Lp1_knext
.Lp1a_sca:
        vmovsd  (%r8), %xmm3
        vmovsd  (%rsi), %xmm4
        vmulsd  %xmm4, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, (%r8)
        addq    $8, %rsi
        addq    $8, %r8
        decq    %r11
        jne     .Lp1a_sca
        jmp     .Lp1_knext

        # ---- scale the finished tmp row by alpha -----------------------
.Lalpha:
        movq    %r13, %r8
        movq    %rdi, %r10
        shrq    $2, %r10
        movq    %rdi, %r11
        andq    $3, %r11
        testq   %r10, %r10
        je      .Lal_tail
.Lal_vec:
        vmovupd (%r8), %ymm3
        vmulpd  %ymm0, %ymm3, %ymm3
        vmovupd %ymm3, (%r8)
        addq    $32, %r8
        decq    %r10
        jne     .Lal_vec
.Lal_tail:
        testq   %r11, %r11
        je      .Lp2
.Lal_sca:
        vmovsd  (%r8), %xmm3
        vmulsd  %xmm0, %xmm3, %xmm3
        vmovsd  %xmm3, (%r8)
        addq    $8, %r8
        decq    %r11
        jne     .Lal_sca

        ####################################################################
        # Phase 2 : D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
        ####################################################################
.Lp2:
        movq    %r14, %r8                   # D pointer at the current l block
        movq    %r15, %rsi                  # C pointer at the current l block
        movq    %rcx, %r11
        shrq    $2, %r11                    # number of 4-wide l blocks
        testq   %r11, %r11
        je      .Lp2_tail

        # ---- 4-wide l blocks -------------------------------------------
.Lblk:
        vxorpd  %ymm5, %ymm5, %ymm5         # accumulator = 0
        movq    %rsi, %r10                  # C[j][block] pointer
        xorl    %r9d, %r9d                  # j = 0
.Lblk_j:
        vbroadcastsd (%r13,%r9,8), %ymm2    # tmp[i][j]
        vmovupd (%r10), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm4
        vaddpd  %ymm4, %ymm5, %ymm5
        leaq    (%r10,%rcx,8), %r10         # next row of C
        incq    %r9
        cmpq    %rdi, %r9                   # j < nj ?
        jb      .Lblk_j
        vmovupd (%r8), %ymm3
        vmulpd  %ymm1, %ymm3, %ymm3         # beta * D
        vaddpd  %ymm5, %ymm3, %ymm3
        vmovupd %ymm3, (%r8)
        addq    $32, %r8
        addq    $32, %rsi
        decq    %r11
        jne     .Lblk

        # ---- scalar tail (nl % 4 elements of l) ------------------------
.Lp2_tail:
        movq    %rcx, %r11
        andq    $3, %r11
        je      .Lnextrow
.Ll_cap:
        vxorpd  %xmm5, %xmm5, %xmm5         # accumulator = 0
        movq    %rsi, %r10
        xorl    %r9d, %r9d
.Ll_j:
        vmovsd  (%r13,%r9,8), %xmm2         # tmp[i][j]
        vmovsd  (%r10), %xmm3               # C[j][l]
        vmulsd  %xmm3, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm5, %xmm5
        leaq    (%r10,%rcx,8), %r10         # next row of C
        incq    %r9
        cmpq    %rdi, %r9
        jb      .Ll_j
        vmovsd  (%r8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3         # beta * D
        vaddsd  %xmm5, %xmm3, %xmm3
        vmovsd  %xmm3, (%r8)
        addq    $8, %r8
        addq    $8, %rsi
        decq    %r11
        jne     .Ll_cap

        # ---- next row of A / tmp / D -----------------------------------
.Lnextrow:
        leaq    (%r12,%rdx,8), %r12         # A   row += 8*nk
        leaq    (%r13,%rdi,8), %r13         # tmp row += 8*nj
        leaq    (%r14,%rcx,8), %r14         # D   row += 8*nl
        decq    %rbx
        jne     .Lrow

        # ---- epilogue --------------------------------------------------
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
