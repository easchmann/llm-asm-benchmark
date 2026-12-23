# =============================================================================
# void trmm(long m, long n, double alpha, const double *A, double *B)
#   System V x86-64 ABI, GNU as, AT&T syntax.  A: m x m unit-lower-triangular
#   (only strictly below-diagonal entries used), B: m x n, both row-major.
#
#   Computes:  B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i]*B[k][j] )
#
#   Each element's floating-point op sequence is identical to the scalar
#   reference: mul,add in ascending-k order, then one multiply by alpha.
#
#   Schedule (no in-place conflict, same mathematical result):
#     Phase 1 (P1): trailing n&3 columns, scalar, source-row k ascending.
#     Phase 2 (P2): groups of 8 rows g = 0,8,...
#        Part A: source rows k=g+1..g+7  ->  row-by-row RMW, 4-col chunks.
#        Part B: source rows k=g+8..m-1  ->  the 8 target rows accumulate in
#                8 ymm registers over 4-column chunks (target row touched
#                exactly once per chunk); sources remain pristine because
#                later groups modify them only afterwards.
#     Phase 3 (P3): multiply entire B by alpha (one rounding per element).
#
#   Only AVX instructions are used (register broadcast is AVX2-allowed),
#   no FMA is used, no calls, runtime m and n.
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

        # args: rdi=m  rsi=n  xmm0=alpha  rcx=A  r8=B
        movq    %rdi, %rbp              # rbp = m
        movq    %rsi, %r14              # r14 = n  (used in P1 only)
        movq    %rdi, %r13
        shlq    $3, %r13                # r13 = 8*m  (A row stride, bytes)
        movq    %rsi, %r15
        shlq    $3, %r15                # r15 = 8*n  (B row stride, bytes)
        movq    %rsi, %r12
        andq    $-4, %r12               # r12 = nt = n & ~3 (vector columns)
        vbroadcastsd %xmm0, %ymm15      # alpha in all lanes

        movq    %rsi, %rax
        subq    %r12, %rax              # t = n - nt
        testq   %rax, %rax
        je      .Lgroups

        # ---------------- P1: trailing (n-nt) columns, scalar ----------------
        movq    %r12, %rdx              # j = nt
.Lp1_j:
        leaq    (%r8,%rdx,8), %rsi      # rsi = &B[0][j]
        addq    %r15, %rsi              # rsi = &B[1][j]
        leaq    (%rcx,%r13), %r9        # r9  = &A[1][0]
        movl    $1, %ebx                # k = 1
.Lp1_k:
        vmovsd  (%rsi), %xmm0           # b  = B[k][j]        (pristine row)
        movq    %r9, %r10               # r10 = &A[k][0]
        leaq    (%r8,%rdx,8), %r11      # r11 = &B[0][j]
        movq    %rbx, %rdi              # count = k  (targets i = 0..k-1)
.Lp1_i:
        vmovsd  (%r10), %xmm1           # a = A[k][i]
        vmulsd  %xmm0, %xmm1, %xmm1     # a*b
        vmovsd  (%r11), %xmm2           # B[i][j]
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r11)
        addq    $8, %r10
        addq    %r15, %r11              # next target row
        decq    %rdi
        jne     .Lp1_i
        addq    %r15, %rsi              # next source row
        addq    %r13, %r9
        incq    %rbx
        cmpq    %rbp, %rbx
        jb      .Lp1_k
        incq    %rdx
        cmpq    %r14, %rdx
        jb      .Lp1_j

        # ---------------- P2: groups of 8 rows ----------------
.Lgroups:
        xorl    %ebx, %ebx              # g = 0
.Lgrp:
        cmpq    %rbp, %rbx
        jae     .Lp3

        # Part A limit: s_max = min(m-g-1, 7)
        movq    %rbp, %rax
        subq    %rbx, %rax
        decq    %rax
        cmpq    $7, %rax
        jbe     .LgotLim
        movl    $7, %eax
.LgotLim:
        movq    %rax, %r14
        testq   %r14, %r14
        je      .LnoA
        movl    $1, %edi                # s = 1   (k = g+s)
.LpA_s:
        xorl    %esi, %esi              # i = 0   (target row g+i)
.LpA_i:
        # r10 = &B[g+s][0]              (source row, still pristine)
        leaq    (%rbx,%rdi), %rax       # g+s
        movq    %rax, %r10
        imulq   %r15, %r10
        addq    %r8, %r10
        # r9 = &A[g+s][g+i]
        imulq   %r13, %rax              # (g+s)*m8
        addq    %rcx, %rax
        leaq    (%rax,%rbx,8), %r9      # + g*8
        leaq    (%r9,%rsi,8), %r9       # + i*8
        # r11 = &B[g+i][0]
        movq    %r15, %r11
        imulq   %rbx, %r11              # g*8n
        movq    %r15, %rax
        imulq   %rsi, %rax              # i*8n
        addq    %rax, %r11
        addq    %r8, %r11
        vbroadcastsd (%r9), %ymm2       # a = A[g+s][g+i]
        xorl    %edx, %edx              # j = 0
.LpA_j:
        movq    %r12, %rax
        subq    %rdx, %rax
        cmpq    $4, %rax
        jl      .LpA_jend
        vmovupd (%r10,%rdx,8), %ymm1
        vmulpd  %ymm2, %ymm1, %ymm1     # a * B[k][j..j+3]
        vmovupd (%r11,%rdx,8), %ymm0
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%rdx,8)
        addq    $4, %rdx
        jmp     .LpA_j
.LpA_jend:
        incq    %rsi
        cmpq    %rdi, %rsi
        jb      .LpA_i
        incq    %rdi
        cmpq    %r14, %rdi
        jbe     .LpA_s
.LnoA:
        # kc = m - g - 8   (number of out-of-group source rows)
        movq    %rbp, %rsi
        subq    %rbx, %rsi
        addq    $-8, %rsi
        jle     .LgrpEnd

        # r9 = &B[g][0]
        movq    %r15, %r9
        imulq   %rbx, %r9
        addq    %r8, %r9
        # r14 = &A[g+8][g]
        leaq    8(%rbx), %rax
        imulq   %r13, %rax
        addq    %rcx, %rax
        leaq    (%rax,%rbx,8), %r14
        xorl    %edx, %edx              # j = 0
.LpB_j:
        movq    %r12, %rax
        subq    %rdx, %rax
        cmpq    $4, %rax
        jl      .LpB_end

        # acc_i (i=0..7) = B[g+i][j..j+3];  r11 walks to &B[g+8][j]
        leaq    (%r9,%rdx,8), %r11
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
        movq    %r14, %r11              # r11 = &A[g+8][g]
.LpB_k:
        vmovupd (%r10), %ymm8           # ymb = B[k][j..j+3]   (pristine row)
        vbroadcastsd (%r11), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm0, %ymm0     # row g   += A[k][g]  * ymb
        vbroadcastsd 8(%r11), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm1, %ymm1     # row g+1 += A[k][g+1]* ymb
        vbroadcastsd 16(%r11), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm2, %ymm2
        vbroadcastsd 24(%r11), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm3, %ymm3
        vbroadcastsd 32(%r11), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm4, %ymm4
        vbroadcastsd 40(%r11), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm5, %ymm5
        vbroadcastsd 48(%r11), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm6, %ymm6
        vbroadcastsd 56(%r11), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm7, %ymm7     # row g+7 += A[k][g+7]* ymb
        addq    %r15, %r10              # next source row
        addq    %r13, %r11              # next A row column g
        decq    %rsi
        jne     .LpB_k
        # store the 8 accumulators back to B[g..g+7][j..j+3]
        movq    %r9, %r10
        leaq    (%r10,%rdx,8), %r10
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

        addq    $4, %rdx
        jmp     .LpB_j
.LpB_end:
.LgrpEnd:
        addq    $8, %rbx
        jmp     .Lgrp

        # ---------------- P3: multiply everything by alpha ----------------
.Lp3:
        movq    %r15, %r14
        shrq    $3, %r14                # restore n
        movq    %rbp, %rax
        imulq   %r14, %rax              # m*n elements
        movq    %rax, %rdi
        movq    %r8, %r9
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
