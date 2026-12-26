        .text
        .globl trmm
        .type   trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#
#   SysV x86-64:  m = %rdi   n = %rsi   alpha = %xmm0
#                 A = %rdx   B = %rcx
#
# Computed (as specified):
#   for i = 0 .. m-1:
#       for j = 0 .. n-1:
#           B[i][j] = alpha * ( B[i][j]
#                               + sum_{k=i+1..m-1} A[k][i] * B[k][j] )
#
# Rows are handled in increasing i.  When row i is processed, every row
# k > i still holds its original input values (rows are written only
# after being used as sources), which is exactly what the reference
# recurrence uses.  Row i is scaled by alpha first, then
# alpha * A[k][i] * B_in[k][*] is accumulated for each k > i.
#
# Layouts: A is m x m row-major (col stride 8, row stride 8*m),
#          B is m x n row-major (col stride 8, row stride 8*n).
#
# Uses AVX (256-bit) vector code with scalar tails.  No function calls.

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
        shlq    $3, %rax                # %rax = 8*n  (B row stride, bytes)
        movq    %rbx, %r8
        shlq    $3, %r8                # %r8  = 8*m  (A row stride, bytes)

        vmovddup %xmm0, %xmm0           # xmm0 = [alpha alpha]

        xorq    %r11, %r11              # i = 0

.Lrow_loop:
        # ---- pointers for row i ----------------------------------------
        movq    %r11, %r10
        imulq   %rax, %r10
        leaq    (%r15,%r10), %rdi       # %rdi = &B[i][0]

        movq    %r11, %r14
        imulq   %rbx, %r14              # i*m
        addq    %r11, %r14              # i*m + i
        leaq    (%r12,%r14,8), %r14     # %r14 = &A[i][i]

        # ---- step 1: B[i][*] = alpha * B[i][*] -----------------------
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
        movsd   (%rdx), %xmm1
        mulsd   %xmm0, %xmm1            # low lane of xmm0 is alpha
        movsd   %xmm1, (%rdx)
        addq    $8, %rdx
        decq    %rsi
        jg      .Lscale_scalar

.Lscale_done:
        # ---- step 2: B[i][*] += sum_{k>i} alpha*A[k][i]*B[k][*] -----
        movq    %rbx, %rcx
        subq    %r11, %rcx
        decq    %rcx                    # %rcx = m - i - 1
        jle     .Lnext_row

        addq    %r8, %r14              # %r14 = &A[i+1][i]
        leaq    (%rdi,%rax), %r10      # %r10 = &B[i+1][0]

.Lk_loop:
        movsd   (%r14), %xmm1           # a = A[k][i]
        xorpd   %xmm2, %xmm2
        ucomisd %xmm2, %xmm1
        je      .Lk_next                # skip exactly-zero coefficient

        vbroadcastsd (%r14), %ymm3     # ymm3 = a a a a

        movq    %r13, %rsi
        movq    %rdi, %rdx              # dst: row i
        movq    %r10, %r9               # src: row k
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
        movsd   (%rdx), %xmm1
        movsd   (%r9), %xmm2
        mulsd   %xmm3, %xmm2           # low lane of ymm3 is a
        addsd   %xmm2, %xmm1
        movsd   %xmm1, (%rdx)
        addq    $8, %rdx
        addq    $8, %r9
        decq    %rsi
        jg      .Lupd_scalar

.Lk_next:
        addq    %r8, %r14              # next A[k+1][i]
        addq    %rax, %r10             # next B[k+1][0]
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
