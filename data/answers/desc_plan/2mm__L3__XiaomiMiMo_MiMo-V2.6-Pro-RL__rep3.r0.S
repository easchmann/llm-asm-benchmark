# mm2 -- tmp = alpha*(A*B);  D = beta*D + tmp*C
#
#   A   : ni x nk      B  : nk x nj     tmp : ni x nj
#   C   : nj x nl      D  : ni x nl
# all row-major; A(i,k) = A + i*nk*8 + k*8, etc.
#
# Signature (System V):
#   rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta r8=tmp r9=A
#   8(%rsp)=B  16(%rsp)=C  24(%rsp)=D    (on entry)
#
# Registers held fixed for the whole run:
#   rbx = ni, rbp = tmp, r12 = nj, r13 = nk, r14 = nl
#   r15 = base of the "right hand" matrix column block (B in phase 1, C in phase 2)
#   ymm15 = {alpha,alpha,alpha,alpha}   ymm14 = {beta,beta,beta,beta}
#   xmm12 = alpha (scalar)              xmm13 = beta (scalar)
#
# NOTE on the plan: a 4-wide block holds 4 doubles, i.e. 32 bytes, so it stores
# 32 bytes and advances the write/base pointers by 32 (the plan text said 16).
# That is corrected here.
#
# No function is called; no AVX-512, no FMA; only AVX (plus AVX2-style
# vbroadcastsd) vector instructions are used.

        .text
        .globl  mm2
        .type   mm2, @function
        .p2align 5
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        # 6 pushes -> stack args: 56(%rsp)=B, 64(%rsp)=C, 72(%rsp)=D

        movq    %rdi, %rbx              # ni
        movq    %rsi, %r12              # nj
        movq    %rdx, %r13              # nk
        movq    %rcx, %r14              # nl
        movq    %r8,  %rbp              # tmp (r9 still holds A)

        # broadcast alpha / beta once
        vbroadcastsd %xmm0, %ymm15      # alpha x 4
        vbroadcastsd %xmm1, %ymm14      # beta  x 4
        vmovapd %xmm0, %xmm12           # scalar alpha
        vmovapd %xmm1, %xmm13           # scalar beta

# =====================================================================
# Phase 1:  tmp = alpha * (A * B)
# =====================================================================
        movq    %rbp, %rdx              # pt  = tmp (walks across rows)
        movq    %r9,  %rsi              # a_row = A
        movq    %rbx, %rdi              # i counter = ni

.L1row:
        movq    56(%rsp), %r15          # B block base, reset every row
        movq    %r12, %rcx
        shrq    $3, %rcx                # n8 = nj >> 3
        movq    %r12, %r8
        andq    $7, %r8                 # rem = nj & 7
        testq   %rcx, %rcx
        je      .L1no8

# ---------- 8-element blocks: two ymm accumulators (4 doubles each) ----
.L1b8:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        movq    %rsi, %rax              # pa = a_row  (reset per block)
        movq    %r15, %r10              # pb = B + j0*8
        movq    %r13, %r11              # k counter = nk
.L1k8:
        vbroadcastsd (%rax), %ymm2      # A[i][k] x 4
        vmovupd (%r10), %ymm3           # B[k][j0..j0+3]
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd 32(%r10), %ymm4         # B[k][j0+4..j0+7]
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        addq    $8, %rax
        leaq    (%r10,%r12,8), %r10     # pb += nj*8   (row stride of B)
        decq    %r11
        jne     .L1k8
        vmulpd  %ymm15, %ymm0, %ymm0    # * alpha
        vmulpd  %ymm15, %ymm1, %ymm1
        vmovupd %ymm0, (%rdx)           # 32 bytes
        vmovupd %ymm1, 32(%rdx)         # 32 bytes
        addq    $64, %rdx
        addq    $64, %r15
        decq    %rcx
        jne     .L1b8

.L1no8:
        cmpq    $4, %r8
        jl      .L1tail

# ---------- 4-element block: one ymm accumulator, 32-byte store ----------
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rsi, %rax
        movq    %r15, %r10
        movq    %r13, %r11
.L1k4:
        vbroadcastsd (%rax), %ymm2
        vmovupd (%r10), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        addq    $8, %rax
        leaq    (%r10,%r12,8), %r10
        decq    %r11
        jne     .L1k4
        vmulpd  %ymm15, %ymm0, %ymm0    # * alpha
        vmovupd %ymm0, (%rdx)           # 4 doubles = 32 bytes
        addq    $32, %rdx
        addq    $32, %r15
        subq    $4, %r8

# ---------- scalar tail: 0..3 remaining columns --------------------------
.L1tail:
        testq   %r8, %r8
        je      .L1rowend
.L1s:
        vxorpd  %ymm0, %ymm0, %ymm0     # s = 0
        movq    %rsi, %rax
        movq    %r15, %r10
        movq    %r13, %r11
.L1sk:
        vmovsd  (%rax), %xmm2           # A[i][k]
        vmovsd  (%r10), %xmm3           # B[k][j]
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        addq    $8, %rax
        leaq    (%r10,%r12,8), %r10
        decq    %r11
        jne     .L1sk
        vmulsd  %xmm12, %xmm0, %xmm0    # * alpha
        vmovsd  %xmm0, (%rdx)
        addq    $8, %rdx
        addq    $8, %r15
        decq    %r8
        jne     .L1s

.L1rowend:
        leaq    (%rsi,%r13,8), %rsi     # a_row += nk*8
        decq    %rdi
        jne     .L1row

# =====================================================================
# Phase 2:  D = beta * D + tmp * C
# =====================================================================
        movq    72(%rsp), %rax          # pd = D
        movq    %rbp, %rsi              # t_row = tmp
        movq    %rbx, %rdi              # i counter = ni

.L2row:
        movq    64(%rsp), %r15          # C block base, reset every row
        movq    %r14, %rcx
        shrq    $3, %rcx                # n8 = nl >> 3
        movq    %r14, %r8
        andq    $7, %r8                 # rem = nl & 7
        testq   %rcx, %rcx
        je      .L2no8

# ---------- 8-element blocks ----------------------------------------
.L2b8:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        movq    %rsi, %rdx              # pt = t_row
        movq    %r15, %r10              # pc = C + l0*8
        movq    %r12, %r11              # j counter = nj
.L2j8:
        vbroadcastsd (%rdx), %ymm2      # tmp[i][j] x 4
        vmovupd (%r10), %ymm3           # C[j][l0..l0+3]
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd 32(%r10), %ymm4         # C[j][l0+4..l0+7]
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        addq    $8, %rdx
        leaq    (%r10,%r14,8), %r10     # pc += nl*8   (row stride of C)
        decq    %r11
        jne     .L2j8
        # D = beta*D + acc   (D is read once and written once)
        vmovupd (%rax), %ymm3
        vmulpd  %ymm14, %ymm3, %ymm3    # beta * D
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, (%rax)
        vmovupd 32(%rax), %ymm3
        vmulpd  %ymm14, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        vmovupd %ymm1, 32(%rax)
        addq    $64, %rax
        addq    $64, %r15
        decq    %rcx
        jne     .L2b8

.L2no8:
        cmpq    $4, %r8
        jl      .L2tail

# ---------- 4-element block (one accumulator, 32-byte store/load) ------
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rsi, %rdx
        movq    %r15, %r10
        movq    %r12, %r11
.L2j4:
        vbroadcastsd (%rdx), %ymm2
        vmovupd (%r10), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        addq    $8, %rdx
        leaq    (%r10,%r14,8), %r10
        decq    %r11
        jne     .L2j4
        vmovupd (%rax), %ymm3
        vmulpd  %ymm14, %ymm3, %ymm3    # beta * D
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, (%rax)           # 4 doubles = 32 bytes
        addq    $32, %rax
        addq    $32, %r15
        subq    $4, %r8

# ---------- scalar tail: 0..3 remaining columns -------------------------
.L2tail:
        testq   %r8, %r8
        je      .L2rowend
.L2s:
        vxorpd  %ymm0, %ymm0, %ymm0     # s = 0
        movq    %rsi, %rdx
        movq    %r15, %r10
        movq    %r12, %r11
.L2sj:
        vmovsd  (%rdx), %xmm2           # tmp[i][j]
        vmovsd  (%r10), %xmm3           # C[j][l]
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        addq    $8, %rdx
        leaq    (%r10,%r14,8), %r10
        decq    %r11
        jne     .L2sj
        vmovsd  (%rax), %xmm3
        vmulsd  %xmm13, %xmm3, %xmm3    # beta * D
        vaddsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax)
        addq    $8, %rax
        addq    $8, %r15
        decq    %r8
        jne     .L2s

.L2rowend:
        leaq    (%rsi,%r12,8), %rsi     # t_row += nj*8
        decq    %rdi
        jne     .L2row

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
