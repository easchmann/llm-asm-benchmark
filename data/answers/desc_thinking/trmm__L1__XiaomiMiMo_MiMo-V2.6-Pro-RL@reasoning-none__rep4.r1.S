        .text
        .globl trmm
        .type   trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# SysV x86-64 args:  m = %rdi   n = %rsi   alpha = %xmm0
#                    A = %rdx   B = %rcx
#
# for i = 0 .. m-1:
#     for j = 0 .. n-1:
#         B[i][j] = alpha * ( B[i][j]
#                             + sum_{k=i+1..m-1} A[k][i] * B[k][j] )
#
# A is m x m row-major (row stride bytes = 8*m) and unit lower
# triangular; only the strict sub-diagonal in column i of A is used.
# B is m x n row-major (row stride bytes = 8*n).  Rows are processed
# from i = 0 upward, so when we process row i the rows k > i still hold
# their original input values, exactly as the specification requires.
#
# Vectorised with AVX 256-bit; scalar tails handle leftovers.

trmm:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              # %rbx = m
        movq    %rsi, %r13              # %r13 = n
        movq    %rdx, %r12              # %r12 = A
        movq    %rcx, %r15              # %r15 = B

        testq   %rbx, %rbx
        jle     .Lreturn
        testq   %r13, %r13
        jle     .Lreturn

        movq    %r13, %rax
        shlq    $3, %rax                # %rax = 8*n  (row stride of B)
        movq    %rbx, %r8
        shlq    $3, %r8                 # %r8  = 8*m  (row stride of A)

        # Fill ymm0 with [alpha alpha alpha alpha].
        #   vmovddup  makes xmm0 = [alpha alpha]
        #   vperm2f128 $0x00 replicates xmm0's low 128 bits into
        #   the upper 128 bits of ymm0.
        vmovddup    %xmm0, %xmm0
        vperm2f128  $0x00, %ymm0, %ymm0, %ymm0

        xorq    %r11, %r11              # %r11 = i = 0

.Lrow_loop:
        # ---- compute pointers for row i -----------------------------
        movq    %r11, %r10
        imulq   %rax, %r10              # i * (8*n)
        leaq    (%r15,%r10), %rdi       # %rdi = &B[i][0]

        movq    %r11, %r14
        imulq   %rbx, %r14              # i*m
        addq    %r11, %r14              # i*m + i
        leaq    (%r12,%r14,8), %r14     # %r14 = &A[i][i]

        # ---- step 1: B[i][*] = alpha * B[i][*] ---------------------
        movq    %r13, %rsi              # columns remaining
        movq    %rdi, %rdx              # running pointer
        cmpq    $4, %rsi
        jb      .Lscale_tail

.Lscale_vec:
        vmovupd (%rdx), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rdx)
        addq    $32, %rdx
        subq    $4, %rsi
        cmpq    $4, %rsi
        jae     .Lscale_vec

.Lscale_tail:
        testq   %rsi, %rsi
        jle     .Lscale_done

.Lscale_scalar:
        vmovsd  (%rdx), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1     # low lane of ymm0 == alpha
        vmovsd  %xmm1, (%rdx)
        addq    $8, %rdx
        decq    %rsi
        jg      .Lscale_scalar

.Lscale_done:
        # ---- step 2: accumulate  sum_{k=i+1..m-1} A[k][i]*alpha*B[k][*]
        # Note: we already scaled row i by alpha and accumulate
        #       alpha * A[k][i] * B[k][*] onto it, which matches the
        #       formula after factoring alpha out:
        #       alpha * (B[i][j] + sum A[k][i]*B[k][j])
        #         = alpha*B[i][j] + sum (alpha*A[k][i])*B[k][j].
        movq    %rbx, %rcx
        subq    %r11, %rcx
        decq    %rcx                    # %rcx = m - i - 1
        jle     .Lnext_row

        addq    %r8, %r14               # %r14 = &A[i+1][i]
        leaq    (%rdi,%rax), %r10       # %r10 = &B[i+1][0]

.Lk_loop:
        vbroadcastsd (%r14), %ymm3      # ymm3 = [a a a a],  a = A[k][i]

        movq    %r13, %rsi
        movq    %rdi, %rdx              # dst: &B[i][0]
        movq    %r10, %r9               # src: &B[k][0]
        cmpq    $4, %rsi
        jb      .Lupd_tail

.Lupd_vec:
        vmovupd (%rdx), %ymm1
        vmovupd (%r9), %ymm2
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rdx)
        addq    $32, %rdx
        addq    $32, %r9
        subq    $4, %rsi
        cmpq    $4, %rsi
        jae     .Lupd_vec

.Lupd_tail:
        testq   %rsi, %rsi
        jle     .Lk_next

.Lupd_scalar:
        vmovsd  (%rdx), %xmm1
        vmovsd  (%r9), %xmm2
        vmulsd  %xmm3, %xmm2, %xmm2     # low lane of ymm3 == a
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx)
        addq    $8, %rdx
        addq    $8, %r9
        decq    %rsi
        jg      .Lupd_scalar

.Lk_next:
        addq    %r8, %r14               # advance to &A[k+1][i]
        addq    %rax, %r10              # advance to &B[k+1][0]
        decq    %rcx
        jg      .Lk_loop

.Lnext_row:
        incq    %r11
        cmpq    %rbx, %r11
        jl      .Lrow_loop

.Lreturn:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   trmm, .-trmm
