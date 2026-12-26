# mm2: D = alpha * A * B * C + beta * D
#
#   A   : ni x nk  (row major)
#   B   : nk x nj  (row major)
#   C   : nj x nl  (row major)
#   D   : ni x nl  (row major, input + output)
#   tmp : ni x nj  (scratch, may hold alpha * A * B)
#
# Stage 1:  tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
# Stage 2:  D[i][l]   = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
#
# GNU as, AT&T syntax, x86-64 Linux, System V ABI.

        .text
        .globl  mm2
        .type   mm2, @function
        .p2align 4
mm2:
        # ---- prologue ------------------------------------------------
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $72, %rsp               # 8 scratch slots (16-byte aligned)

        # stack args: B at 128(%rsp), C at 136(%rsp), D at 144(%rsp)
        movq    128(%rsp), %r14         # r14 = B
        movq    136(%rsp), %r13         # r13 = C
        movq    144(%rsp), %r12         # r12 = D
        movq    %r9,  %r15              # r15 = A
        movq    %r8,  %rbx              # rbx = tmp

        vbroadcastsd %xmm0, %ymm0       # ymm0 = alpha (broadcast)
        vbroadcastsd %xmm1, %ymm1       # ymm1 = beta  (broadcast)

        # ---- byte offsets inside a row where each kernel stops --------
        # stage 1 (stride over nj = %rsi):
        #   0(%rsp)  = 64*floor(nj/8)                (end of 8-wide blocks)
        #   8(%rsp)  = above + 32 if (nj%8) >= 4     (end of 4-wide block)
        #   16(%rsp) = above + 16 if (nj%4) >= 2     (end of 2-wide block)
        #   24(%rsp) = 8*nj                          (end, 1-wide block)
        movq    %rsi, %rax
        andq    $-8, %rax
        shlq    $3, %rax
        movq    %rax, (%rsp)
        leaq    32(%rax), %r10
        movq    %rsi, %r8
        andq    $7, %r8
        cmpq    $4, %r8
        cmovae  %r10, %rax
        movq    %rax, 8(%rsp)
        leaq    16(%rax), %r10
        movq    %rsi, %r8
        andq    $3, %r8
        cmpq    $2, %r8
        cmovae  %r10, %rax
        movq    %rax, 16(%rsp)
        leaq    (,%rsi,8), %r10
        movq    %r10, 24(%rsp)

        # stage 2 (stride over nl = %rcx): same scheme in 32..56(%rsp)
        movq    %rcx, %rax
        andq    $-8, %rax
        shlq    $3, %rax
        movq    %rax, 32(%rsp)
        leaq    32(%rax), %r10
        movq    %rcx, %r8
        andq    $7, %r8
        cmpq    $4, %r8
        cmovae  %r10, %rax
        movq    %rax, 40(%rsp)
        leaq    16(%rax), %r10
        movq    %rcx, %r8
        andq    $3, %r8
        cmpq    $2, %r8
        cmovae  %r10, %rax
        movq    %rax, 48(%rsp)
        leaq    (,%rcx,8), %r10
        movq    %r10, 56(%rsp)
        # 64..71(%rsp) unused

        # ==============================================================
        # Stage 1:  tmp = alpha * (A * B)
        #   %r11 = i, %rax = pA, %r8 = pT, %r9 = byte offset in row,
        #   %r10 = pB, %rbp = k
        # ==============================================================
        xorq    %r11, %r11              # i = 0
        movq    %r15, %rax              # pA = &A[0][0]
        movq    %rbx, %r8               # pT = &tmp[0][0]
.L1_rows:
        cmpq    %rdi, %r11
        jge     .L1_done
        xorq    %r9, %r9                # w = 0

        # ---------- 8 wide: 2 x ymm accumulator -----------------------
.L1_w8:
        cmpq    (%rsp), %r9
        jae     .L1_w4
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        leaq    (%r14,%r9), %r10        # pB = &B[0][j0]
        xorq    %rbp, %rbp              # k = 0  (nk >= 1)
.L1_w8k:
        vbroadcastsd (%rax,%rbp,8), %ymm4
        vmovupd (%r10),      %ymm5
        vmovupd 32(%r10),    %ymm6
        vmulpd  %ymm4, %ymm5, %ymm5
        vmulpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm5, %ymm2, %ymm2
        vaddpd  %ymm6, %ymm3, %ymm3
        leaq    (%r10,%rsi,8), %r10     # next row of B
        addq    $1, %rbp
        cmpq    %rdx, %rbp
        jl      .L1_w8k
        vmulpd  %ymm0, %ymm2, %ymm2
        vmulpd  %ymm0, %ymm3, %ymm3
        vmovupd %ymm2, (%r8,%r9)
        vmovupd %ymm3, 32(%r8,%r9)
        addq    $64, %r9
        jmp     .L1_w8

        # ---------- 4 wide: 1 x ymm accumulator -----------------------
.L1_w4:
        cmpq    8(%rsp), %r9
        jae     .L1_w2
        vxorpd  %ymm2, %ymm2, %ymm2
        leaq    (%r14,%r9), %r10
        xorq    %rbp, %rbp
.L1_w4k:
        vbroadcastsd (%rax,%rbp,8), %ymm4
        vmovupd (%r10), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        leaq    (%r10,%rsi,8), %r10
        addq    $1, %rbp
        cmpq    %rdx, %rbp
        jl      .L1_w4k
        vmulpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm2, (%r8,%r9)
        addq    $32, %r9
        jmp     .L1_w4

        # ---------- 2 wide: 1 x xmm accumulator -----------------------
.L1_w2:
        cmpq    16(%rsp), %r9
        jae     .L1_w1
        vxorpd  %xmm2, %xmm2, %xmm2
        leaq    (%r14,%r9), %r10
        xorq    %rbp, %rbp
.L1_w2k:
        vbroadcastsd (%rax,%rbp,8), %ymm4
        vmovupd (%r10), %xmm5
        vmulpd  %xmm4, %xmm5, %xmm5
        vaddpd  %xmm5, %xmm2, %xmm2
        leaq    (%r10,%rsi,8), %r10
        addq    $1, %rbp
        cmpq    %rdx, %rbp
        jl      .L1_w2k
        vmulpd  %xmm0, %xmm2, %xmm2
        vmovupd %xmm2, (%r8,%r9)
        addq    $16, %r9
        jmp     .L1_w2

        # ---------- 1 wide: scalar accumulator ------------------------
.L1_w1:
        cmpq    24(%rsp), %r9
        jae     .L1_next
        vxorpd  %xmm2, %xmm2, %xmm2
        leaq    (%r14,%r9), %r10
        xorq    %rbp, %rbp
.L1_w1k:
        vmovsd  (%rax,%rbp,8), %xmm4
        vmovsd  (%r10),        %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        leaq    (%r10,%rsi,8), %r10
        addq    $1, %rbp
        cmpq    %rdx, %rbp
        jl      .L1_w1k
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r8,%r9)
        addq    $8, %r9
        jmp     .L1_w1

.L1_next:
        leaq    (%rax,%rdx,8), %rax     # pA += 8*nk
        leaq    (%r8,%rsi,8), %r8       # pT += 8*nj
        addq    $1, %r11
        jmp     .L1_rows
.L1_done:

        # ==============================================================
        # Stage 2:  D = tmp * C + beta * D
        #   %r11 = i, %rax = pT, %r8 = pD, %r9 = byte offset in row,
        #   %r10 = pC, %rbp = j
        # ==============================================================
        xorq    %r11, %r11              # i = 0
        movq    %rbx, %rax              # pT = &tmp[0][0]
        movq    %r12, %r8               # pD = &D[0][0]
.L2_rows:
        cmpq    %rdi, %r11
        jge     .L2_done
        xorq    %r9, %r9                # w = 0

        # ---------- 8 wide -------------------------------------------
.L2_w8:
        cmpq    32(%rsp), %r9
        jae     .L2_w4
        vmovupd (%r8,%r9),      %ymm2   # beta * D[i][l0 .. l0+3]
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd 32(%r8,%r9),    %ymm3
        vmulpd  %ymm1, %ymm3, %ymm3
        leaq    (%r13,%r9), %r10        # pC = &C[0][l0]
        xorq    %rbp, %rbp              # j = 0  (nj >= 1)
.L2_w8j:
        vbroadcastsd (%rax,%rbp,8), %ymm4
        vmovupd (%r10),      %ymm5
        vmovupd 32(%r10),    %ymm6
        vmulpd  %ymm4, %ymm5, %ymm5
        vmulpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm5, %ymm2, %ymm2
        vaddpd  %ymm6, %ymm3, %ymm3
        leaq    (%r10,%rcx,8), %r10     # next row of C
        addq    $1, %rbp
        cmpq    %rsi, %rbp
        jl      .L2_w8j
        vmovupd %ymm2, (%r8,%r9)
        vmovupd %ymm3, 32(%r8,%r9)
        addq    $64, %r9
        jmp     .L2_w8

        # ---------- 4 wide -------------------------------------------
.L2_w4:
        cmpq    40(%rsp), %r9
        jae     .L2_w2
        vmovupd (%r8,%r9), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        leaq    (%r13,%r9), %r10
        xorq    %rbp, %rbp
.L2_w4j:
        vbroadcastsd (%rax,%rbp,8), %ymm4
        vmovupd (%r10), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        leaq    (%r10,%rcx,8), %r10
        addq    $1, %rbp
        cmpq    %rsi, %rbp
        jl      .L2_w4j
        vmovupd %ymm2, (%r8,%r9)
        addq    $32, %r9
        jmp     .L2_w4

        # ---------- 2 wide -------------------------------------------
.L2_w2:
        cmpq    48(%rsp), %r9
        jae     .L2_w1
        vmovupd (%r8,%r9), %xmm2
        vmulpd  %xmm1, %xmm2, %xmm2
        leaq    (%r13,%r9), %r10
        xorq    %rbp, %rbp
.L2_w2j:
        vbroadcastsd (%rax,%rbp,8), %ymm4
        vmovupd (%r10), %xmm5
        vmulpd  %xmm4, %xmm5, %xmm5
        vaddpd  %xmm5, %xmm2, %xmm2
        leaq    (%r10,%rcx,8), %r10
        addq    $1, %rbp
        cmpq    %rsi, %rbp
        jl      .L2_w2j
        vmovupd %xmm2, (%r8,%r9)
        addq    $16, %r9
        jmp     .L2_w2

        # ---------- 1 wide -------------------------------------------
.L2_w1:
        cmpq    56(%rsp), %r9
        jae     .L2_next
        vmovsd  (%r8,%r9), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2     # beta * D[i][l0]
        leaq    (%r13,%r9), %r10
        xorq    %rbp, %rbp
.L2_w1j:
        vmovsd  (%rax,%rbp,8), %xmm4
        vmovsd  (%r10),        %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        leaq    (%r10,%rcx,8), %r10
        addq    $1, %rbp
        cmpq    %rsi, %rbp
        jl      .L2_w1j
        vmovsd  %xmm2, (%r8,%r9)
        addq    $8, %r9
        jmp     .L2_w1

.L2_next:
        leaq    (%rax,%rsi,8), %rax     # pT += 8*nj
        leaq    (%r8,%rcx,8), %r8       # pD += 8*nl
        addq    $1, %r11
        jmp     .L2_rows

.L2_done:
        vzeroupper
        addq    $72, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
