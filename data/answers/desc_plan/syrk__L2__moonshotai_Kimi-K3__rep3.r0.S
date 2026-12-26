        .text
        .globl  syrk
        .type   syrk, @function

# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
#
# System V AMD64 ABI:
#   n     = rdi
#   m     = rsi
#   alpha = xmm0
#   beta  = xmm1
#   C     = rdx
#   A     = rcx
#
# Register use in body:
#   rdi (n), rsi (m), rdx (C), rcx (A), xmm0 (alpha), xmm1 (beta)
#       stay in their incoming registers for the whole function.
#   r8  = 8*m   byte stride of an A row
#   r9  = 8*n   byte stride of a C row
#   r15 = m & -4  (end of vectorized k-range / start of scalar tail)
#   r12 = i, r13 = j           (callee-saved loop counters)
#   rbp = &A[i][0], r14 = &C[i][0], rbx = &A[j][0]   (row pointers)
#   rax = k (element index)
#   ymm2 = vector accumulator for the dot product
#   xmm2 = reduced scalar dot, then final result
#   ymm3/xmm3 = load/product scratch

syrk:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        leaq    0(,%rsi,8), %r8       # r8 = 8*m
        leaq    0(,%rdi,8), %r9       # r9 = 8*n
        movq    %rsi, %r15
        andq    $-4, %r15             # r15 = m rounded down to multiple of 4

        xorl    %r12d, %r12d          # i = 0
        movq    %rcx, %rbp            # rbp = &A[0][0]
        movq    %rdx, %r14            # r14 = &C[0][0]

.Louter:
        xorl    %r13d, %r13d          # j = 0
        movq    %rcx, %rbx            # rbx = &A[0][0]

.Linner:
# ---- dot(A row i, A row j) over m elements, j <= i ----
        vxorpd  %ymm2, %ymm2, %ymm2   # accumulator = 0
        xorl    %eax, %eax            # k = 0

# vector part: 4 doubles per iteration, k in [0, m&-4)
.Lkvec:
        cmpq    %r15, %rax
        jge     .Lkvec_done
        vmovupd (%rbp,%rax,8), %ymm3  # load A[i][k..k+3]
        vmulpd  (%rbx,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    $4, %rax
        jmp     .Lkvec
.Lkvec_done:

# horizontal sum of 4 lanes -> low double of xmm2
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2   # 2 partial sums
        vunpckhpd %xmm2, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2   # 1 partial sum in low double

# scalar tail: k in [m&-4, m)  (0..3 iterations)
.Lktail:
        cmpq    %rsi, %rax
        jge     .Lktail_done
        vmovsd  (%rbp,%rax,8), %xmm3
        vmulsd  (%rbx,%rax,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $1, %rax
        jmp     .Lktail
.Lktail_done:

# C[i][j] = alpha*dot + beta*C[i][j]
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  (%r14,%r13,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r14,%r13,8)  # only j <= i is ever written

        addq    %r8, %rbx             # next A row j
        addq    $1, %r13              # j++
        cmpq    %r12, %r13
        jle     .Linner               # while j <= i

        addq    %r8, %rbp             # next A row i
        addq    %r9, %r14             # next C row i
        addq    $1, %r12              # i++
        cmpq    %rdi, %r12
        jl      .Louter               # while i < n

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
