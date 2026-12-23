# =============================================================================
#  void trmm(long m, long n, double alpha, const double *A, double *B)
#
#  System V AMD64 ABI argument registers:
#        rdi = m
#        rsi = n
#       xmm0 = alpha
#        rdx = A   (m x m unit lower triangular, row-major; only entries
#                  A[k][i] with k > i are ever read)
#        rcx = B   (m x n, row-major, overwritten in place)
#        (A and B do not overlap, m,n >= 1)
#
#  Result (identical to the serial reference, incl. rounding order):
#      B[i][j] = alpha * ( B0[i][j] + sum_{k=i+1..m-1} A[k][i] * B0[k][j] )
#  All source values are ORIGINAL B values, each element accumulates the
#  products in ascending-k order, and alpha is applied by one final multiply.
#
#  Schedule:
#    P1  trailing (n & 3) columns: scalar, exact reference loop order.
#    P2  target rows in groups of 8 (g = 0, 8, 16, ...):
#        Part A  intra-group sources k = g+1..g+7: row-by-row read-modify-write
#                over 4-column chunks (ascending s: source g+s is read before
#                it is first written at s+1).
#        Part B  sources k = g+8..m-1: eight target rows live in ymm0..ymm7
#                over 4-column chunks (4 col-block boundaries: nt = n & ~3);
#                source rows are targets of later groups only => pristine.
#    P3  whole B multiplied by alpha.
# =============================================================================

        .text
        .p2align 5
        .globl  trmm
        .type   trmm, @function

trmm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # ------------------------------- setup -------------------------------
        # rdi=m  rsi=n  xmm0=alpha  rdx=A  rcx=B
        movq    %rdx, %r14              # r14 = A
        movq    %rcx, %r8               # r8  = B
        movq    %rdi, %rbp              # rbp = m
        movq    %rsi, %rcx              # rcx = n   (bound for P1's j loop)
        movq    %rsi, %r15
        shlq    $3, %r15                # r15 = 8n  (B row stride, bytes)
        movq    %rdi, %r13
        shlq    $3, %r13                # r13 = 8m  (A row stride, bytes)
        movq    %rsi, %r12
        andq    $-4, %r12               # r12 = nt = n & ~3 (vector columns)
        vbroadcastsd %xmm0, %ymm15      # ymm15 = alpha in all 4 lanes

        movq    %rcx, %rax
        subq    %r12, %rax              # t = n - nt  (0..3)
        testq   %rax, %rax
        je      .Lgroups

        # ---------------- P1: trailing (n-nt) columns, scalar ----------------
        movq    %r12, %rdx              # j = nt
.Lp1_j:
        leaq    (%r8,%rdx,8), %rsi      # &B[0][j]
        addq    %r15, %rsi              # rsi = &B[1][j]  (source-row cursor)
        leaq    (%r14,%r13), %r9        # r9  = &A[1][0]  (A-row cursor)
        movl    $1, %ebx                # k = 1
.Lp1_k:
        vmovsd  (%rsi), %xmm0           # xmm0 = B[k][j]  (row k still pristine)
        movq    %r9, %r10               # r10 = &A[k][0]
        leaq    (%r8,%rdx,8), %r11      # r11 = &B[0][j]  (target-row cursor)
        movq    %rbx, %rdi              # count = k  (targets i = 0..k-1)
.Lp1_i:
        vmovsd  (%r10), %xmm1           # A[k][i]
        vmulsd  %xmm0, %xmm1, %xmm1     # A[k][i] * B[k][j]
        vmovsd  (%r11), %xmm2           # B[i][j]
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r11)
        addq    $8, %r10                # -> &A[k][i+1]
        addq    %r15, %r11              # -> &B[i+1][j]
        decq    %rdi
        jne     .Lp1_i
        addq    %r15, %rsi              # next source row
        addq    %r13, %r9               # next A row
        incq    %rbx                    # k++
        cmpq    %rbp, %rbx
        jb      .Lp1_k
        incq    %rdx                    # j++
        cmpq    %rcx, %rdx
        jb      .Lp1_j

        # ---------------- P2: process rows in groups of 8 ---------------------
.Lgroups:
        xorl    %ebx, %ebx              # g = 0
.Lgrp:
        cmpq    %rbp, %rbx
        jae     .Lp3                    # all groups done

        # Part A limit: s_max = min(m-g-1, 7)   (source k = g+s, 1 <= s <= s_max)
        movq    %rbp, %rax
        subq    %rbx, %rax
        decq    %rax
        cmpq    $7, %rax
        jbe     .LgotLim
        movl    $7, %eax
.LgotLim:
        movq    %rax, %rcx              # rcx = s_max  (>= 0)

        # ---- Part A: intra-group sources, row-by-row RMW on 4-col chunks ----
        testq   %rcx, %rcx
        je      .LnoA
        movl    $1, %edi                # s = 1   (source k = g+s)
.LpA_s:
        xorl    %esi, %esi              # i = 0   (target row g+i, i < s)
.LpA_i:
        leaq    (%rbx,%rdi), %rax       # rax = g+s
        movq    %rax, %r10
        imulq   %r15, %r10
        addq    %r8, %r10               # r10 = &B[g+s][0]     (source row)
        imulq   %r13, %rax
        addq    %r14, %rax              # &A[g+s][0]
        leaq    (%rax,%rbx,8), %r9
        leaq    (%r9,%rsi,8), %r9       # r9 = &A[g+s][g+i]
        movq    %r15, %r11
        imulq   %rbx, %r11              # g*8n
        movq    %r15, %rax
        imulq   %rsi, %rax              # i*8n
        addq    %rax, %r11
        addq    %r8, %r11               # r11 = &B[g+i][0]     (target row)
        vbroadcastsd (%r9), %ymm2       # a = A[g+s][g+i]
        xorl    %edx, %edx              # j = 0
.LpA_j:
        movq    %r12, %rax
        subq    %rdx, %rax
        cmpq    $4, %rax
        jl      .LpA_jend               # fewer than 4 columns left
        vmovupd (%r10,%rdx,8), %ymm1    # B[k][j..j+3]
        vmulpd  %ymm2, %ymm1, %ymm1     # a * B[k][j..j+3]
        vmovupd (%r11,%rdx,8), %ymm0    # B[i][j..j+3]
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%rdx,8)
        addq    $4, %rdx
        jmp     .LpA_j
.LpA_jend:
        incq    %rsi                    # i++
        cmpq    %rdi, %rsi
        jb      .LpA_i                  # i < s
        incq    %rdi                    # s++
        cmpq    %rcx, %rdi
        jbe     .LpA_s                  # s <= s_max

        # ---- Part B: out-of-group sources, 8 targets kept in registers ------
.LnoA:
        movq    %rbp, %rdi
        subq    %rbx, %rdi
        addq    $-8, %rdi               # rdi = kc = m - g - 8
        jle     .LgrpEnd                # no source row below the group

        movq    %r15, %r9
        imulq   %rbx, %r9
        addq    %r8, %r9                # r9 = &B[g][0]
        leaq    8(%rbx), %rax           # g+8
        imulq   %r13, %rax
        addq    %r14, %rax              # &A[g+8][0]
        leaq    (%rax,%rbx,8), %rcx     # rcx = &A[g+8][g]
        xorl    %edx, %edx              # j = 0
.LpB_j:
        movq    %r12, %rax
        subq    %rdx, %rax
        cmpq    $4, %rax
        jl      .LpB_end                # fewer than 4 columns left

        # acc[i] <- B[g+i][j..j+3], i = 0..7
        leaq    (%r9,%rdx,8), %r11      # &B[g][j]
        vmovupd (%r11), %ymm0
        addq    %r15, %r11
        vmovupd (%r11), %ymm1
        addq    %r15, %r11
        vmovupd (%r11), %ymm2
        addq    %r15, %r11
        vmovupd (%r11), %ymm3
        addq    %r15, %r11
        vmovupd (%r11), %ymm4
        addq    %r15, %r11
        vmovupd (%r11), %ymm5
        addq    %r15, %r11
        vmovupd (%r11), %ymm6
        addq    %r15, %r11
        vmovupd (%r11), %ymm7
        addq    %r15, %r11              # r11 = &B[g+8][j]
        movq    %r11, %r10              # r10 = source-row chunk cursor
        movq    %rcx, %r11              # r11 = &A[g+8][g]
        movq    %rdi, %rsi              # rsi = kc  (reloaded for every chunk)
.LpB_k:
        vmovupd (%r10), %ymm8           # ymb = B[k][j..j+3]  (pristine row)
        vbroadcastsd  0(%r11), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm0, %ymm0     # B[g]   += A[k][g]   * ymb
        vbroadcastsd  8(%r11), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm1, %ymm1     # B[g+1] += A[k][g+1] * ymb
        vbroadcastsd 16(%r11), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm2, %ymm2     # B[g+2] += A[k][g+2] * ymb
        vbroadcastsd 24(%r11), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm3, %ymm3     # B[g+3] += A[k][g+3] * ymb
        vbroadcastsd 32(%r11), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm4, %ymm4     # B[g+4] += A[k][g+4] * ymb
        vbroadcastsd 40(%r11), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm5, %ymm5     # B[g+5] += A[k][g+5] * ymb
        vbroadcastsd 48(%r11), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm6, %ymm6     # B[g+6] += A[k][g+6] * ymb
        vbroadcastsd 56(%r11), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm7, %ymm7     # B[g+7] += A[k][g+7] * ymb
        addq    %r15, %r10              # next source row
        addq    %r13, %r11              # next A row, column g
        decq    %rsi
        jne     .LpB_k

        # store the eight accumulators: B[g..g+7][j..j+3] <- acc[0..7]
        movq    %r9, %r10
        leaq    (%r10,%rdx,8), %r10     # &B[g][j]
        vmovupd %ymm0, (%r10)
        addq    %r15, %r10
        vmovupd %ymm1, (%r10)
        addq    %r15, %r10
        vmovupd %ymm2, (%r10)
        addq    %r15, %r10
        vmovupd %ymm3, (%r10)
        addq    %r15, %r10
        vmovupd %ymm4, (%r10)
        addq    %r15, %r10
        vmovupd %ymm5, (%r10)
        addq    %r15, %r10
        vmovupd %ymm6, (%r10)
        addq    %r15, %r10
        vmovupd %ymm7, (%r10)

        addq    $4, %rdx                # next 4-column chunk
        jmp     .LpB_j
.LpB_end:
.LgrpEnd:
        addq    $8, %rbx                # next group
        jmp     .Lgrp

        # ---------------- P3: multiply every element by alpha ----------------
.Lp3:
        movq    %r15, %rdx
        shrq    $3, %rdx                # rdx = n
        movq    %rbp, %rax
        imulq   %rdx, %rax              # rax = m*n elements
        movq    %rax, %rdi
        movq    %r8, %r9                # r9 = B
.Lp3_4:
        cmpq    $4, %rdi
        jl      .Lp3_rest
        vmovupd (%r9), %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r9)
        addq    $32, %r9
        subq    $4, %rdi
        jmp     .Lp3_4
.Lp3_rest:
        testq   %rdi, %rdi
        je      .Lout
.Lp3_1:
        vmovsd  (%r9), %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)
        addq    $8, %r9
        decq    %rdi
        jne     .Lp3_1
.Lout:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   trmm, .-trmm
        .section .note.GNU-stack,"",@progbits
