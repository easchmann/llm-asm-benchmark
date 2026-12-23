# ---------------------------------------------------------------------------
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D);
#
#   D = alpha * A * B * C + beta * D
#
#   A : ni x nk      B : nk x nj      tmp : ni x nj
#   C : nj x nl      D : ni x nl
#   all row major, element (i,j) of a matrix with c columns is at i*c + j.
#
# Registers on entry:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D
#
# Register map used in the body (after the prologue):
#   r12 = nl, r13 = ni, r14 = nj, r15 = nk
#   r8  = tmp, r9 = A  (r9 re-used as end pointer later)
#   0(%rsp) = alpha , 8(%rsp) = beta
#   56(%rsp) = B , 64(%rsp) = C , 72(%rsp) = D
#
# Pass 1 : D        = beta * D                      (element wise)
# Pass 2 : tmp      = alpha * (A * B)               (ni x nj)
# Pass 3 : D        = D + tmp * C                   (D += tmp*C)
#
# Only VEX encoded integer/floating point instructions are used
# (SSE2/AVX/AVX2, no FMA, no AVX-512).
# ---------------------------------------------------------------------------

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp               # spill slots for alpha/beta

        vmovsd  %xmm0, 0(%rsp)          # alpha
        vmovsd  %xmm1, 8(%rsp)          # beta

        movq    %rdi, %r13              # ni
        movq    %rsi, %r14              # nj
        movq    %rdx, %r15              # nk
        movq    %rcx, %r12              # nl
        # r8 = tmp , r9 = A (kept)

# =====================================================================
# (1)  D = beta * D
# =====================================================================
        movq    72(%rsp), %rdi          # rdi = D
        movq    %r13, %rdx
        imulq   %r12, %rdx              # rdx = ni*nl  (total elements)
        xorl    %r10d, %r10d            # r10 = index
        movq    %rdx, %rcx
        shrq    $2, %rcx                # number of 4-wide blocks
        je      .Lk1_scal
        vbroadcastsd 8(%rsp), %ymm0     # beta in all 4 lanes
.Lk1_vec:
        vmovupd (%rdi,%r10,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rdi,%r10,8)
        addq    $4, %r10
        decq    %rcx
        jnz     .Lk1_vec
.Lk1_scal:
        cmpq    %rdx, %r10
        jae     .Lk1_done
        vmovsd  8(%rsp), %xmm1
.Lk1_sloop:
        vmovsd  (%rdi,%r10,8), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdi,%r10,8)
        incq    %r10
        cmpq    %rdx, %r10
        jb      .Lk1_sloop
.Lk1_done:

# =====================================================================
# (2)  tmp = alpha * (A * B)
#      for every row i of tmp:
#        column blocks of 16, then 4 (accumulators in registers),
#        then a scalar tail (at most 3 columns),
#        finally multiply the whole tmp row by alpha.
# =====================================================================
        movq    %r9, %rsi               # rsi = A row pointer
        movq    %r8, %rax               # rax = tmp row pointer
        movq    56(%rsp), %rdi          # rdi = B base
        movq    %r13, %r9
        imulq   %r14, %r9               # ni*nj
        leaq    (%r8,%r9,8), %r9        # r9 = end of tmp

.Lk2_row:
        cmpq    %r9, %rax
        jae     .Lk2_done

        # ---- blocks of 16 columns ---------------------------------
        xorl    %r10d, %r10d            # j = 0
.Lk2_b16:
        leaq    16(%r10), %rdx
        cmpq    %r14, %rdx
        ja      .Lk2_b4
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        leaq    (%rdi,%r10,8), %r11     # &B[0][j]
        xorl    %ecx, %ecx              # k = 0
.Lk2_b16k:
        cmpq    %r15, %rcx
        jae     .Lk2_b16s
        vbroadcastsd (%rsi,%rcx,8), %ymm5      # A[i][k]
        vmovupd 0(%r11), %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm1, %ymm0, %ymm1
        vmovupd 32(%r11), %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm2
        vmovupd 64(%r11), %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm3
        vmovupd 96(%r11), %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm0, %ymm4
        leaq    (%r11,%r14,8), %r11     # next row of B
        incq    %rcx
        jmp     .Lk2_b16k
.Lk2_b16s:
        vmovupd %ymm1, 0(%rax,%r10,8)
        vmovupd %ymm2, 32(%rax,%r10,8)
        vmovupd %ymm3, 64(%rax,%r10,8)
        vmovupd %ymm4, 96(%rax,%r10,8)
        addq    $16, %r10
        jmp     .Lk2_b16

        # ---- blocks of 4 columns ----------------------------------
.Lk2_b4:
        leaq    4(%r10), %rdx
        cmpq    %r14, %rdx
        ja      .Lk2_tail
        vxorpd  %ymm1, %ymm1, %ymm1
        leaq    (%rdi,%r10,8), %r11
        xorl    %ecx, %ecx
.Lk2_b4k:
        cmpq    %r15, %rcx
        jae     .Lk2_b4s
        vbroadcastsd (%rsi,%rcx,8), %ymm5
        vmovupd (%r11), %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm1, %ymm0, %ymm1
        leaq    (%r11,%r14,8), %r11
        incq    %rcx
        jmp     .Lk2_b4k
.Lk2_b4s:
        vmovupd %ymm1, (%rax,%r10,8)
        addq    $4, %r10
        jmp     .Lk2_b4

        # ---- scalar tail ( <= 3 columns ) ---------------------------
.Lk2_tail:
        cmpq    %r14, %r10
        jae     .Lk2_scale
.Lk2_tj:
        vxorpd  %xmm1, %xmm1, %xmm1     # sum = 0
        leaq    (%rdi,%r10,8), %r11     # &B[0][j]
        xorl    %ecx, %ecx
.Lk2_tk:
        cmpq    %r15, %rcx
        jae     .Lk2_tjs
        vmovsd  (%rsi,%rcx,8), %xmm2
        vmulsd  (%r11), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        leaq    (%r11,%r14,8), %r11
        incq    %rcx
        jmp     .Lk2_tk
.Lk2_tjs:
        vmovsd  %xmm1, (%rax,%r10,8)
        incq    %r10
        cmpq    %r14, %r10
        jb      .Lk2_tj

        # ---- scale the tmp row by alpha -----------------------------
.Lk2_scale:
        vbroadcastsd 0(%rsp), %ymm6     # alpha
        xorl    %r10d, %r10d
.Lk2_sv:
        leaq    4(%r10), %rdx
        cmpq    %r14, %rdx
        ja      .Lk2_ss
        vmovupd (%rax,%r10,8), %ymm0
        vmulpd  %ymm6, %ymm0, %ymm0
        vmovupd %ymm0, (%rax,%r10,8)
        addq    $4, %r10
        jmp     .Lk2_sv
.Lk2_ss:
        cmpq    %r14, %r10
        jae     .Lk2_next
        vmovsd  0(%rsp), %xmm6
.Lk2_ssl:
        vmovsd  (%rax,%r10,8), %xmm0
        vmulsd  %xmm6, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax,%r10,8)
        incq    %r10
        cmpq    %r14, %r10
        jb      .Lk2_ssl

.Lk2_next:
        leaq    (%rax,%r14,8), %rax     # next tmp row
        leaq    (%rsi,%r15,8), %rsi     # next A row
        jmp     .Lk2_row
.Lk2_done:

# =====================================================================
# (3)  D = D + tmp * C      (for every row i: D[i][*] += tmp[i][j]*C[j][*])
# =====================================================================
        movq    %r8, %rsi               # tmp row pointer
        movq    72(%rsp), %rax          # D row pointer
        movq    %r13, %r9
        imulq   %r12, %r9               # ni*nl
        leaq    (%rax,%r9,8), %r9       # end of D

.Lk3_row:
        cmpq    %r9, %rax
        jae     .Lk3_done
        movq    64(%rsp), %r11          # C row pointer (reset each i)
        xorl    %r10d, %r10d            # j = 0
.Lk3_j:
        cmpq    %r14, %r10
        jae     .Lk3_next
        vmovsd  (%rsi,%r10,8), %xmm7    # f = tmp[i][j]
        vbroadcastsd %xmm7, %ymm6       # f in all 4 lanes
        xorl    %ecx, %ecx              # l = 0
.Lk3_lv:
        leaq    4(%rcx), %rdx
        cmpq    %r12, %rdx
        ja      .Lk3_ls
        vmovupd (%rax,%rcx,8), %ymm0    # D[i][l..]
        vmovupd (%r11,%rcx,8), %ymm1    # C[j][l..]
        vmulpd  %ymm6, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rax,%rcx,8)
        addq    $4, %rcx
        jmp     .Lk3_lv
.Lk3_ls:
        cmpq    %r12, %rcx
        jae     .Lk3_jn
.Lk3_lsl:
        vmovsd  (%r11,%rcx,8), %xmm0
        vmulsd  %xmm7, %xmm0, %xmm0
        vaddsd  (%rax,%rcx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rax,%rcx,8)
        incq    %rcx
        cmpq    %r12, %rcx
        jb      .Lk3_lsl
.Lk3_jn:
        incq    %r10
        leaq    (%r11,%r12,8), %r11     # next C row
        jmp     .Lk3_j
.Lk3_next:
        leaq    (%rax,%r12,8), %rax     # next D row
        leaq    (%rsi,%r14,8), %rsi     # next tmp row
        jmp     .Lk3_row
.Lk3_done:

# ---------------------------------------------------------------------------
        vzeroupper
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        ret
        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
