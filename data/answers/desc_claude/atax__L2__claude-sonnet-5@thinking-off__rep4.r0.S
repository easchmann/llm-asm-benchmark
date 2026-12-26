# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# Computes:
#   tmp = A * x        (length m)
#   y   = A^T * tmp     (length n)

.text
.globl atax
.type atax, @function

atax:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    # save args
    movq    %rdi, %r12      # m
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A
    movq    %rcx, %r15      # x
    movq    %r8,  %rbp      # y
    movq    %r9,  %rbx      # tmp

    # First: zero y[0..n-1]
    xorq    %rax, %rax
.zero_y:
    cmpq    %r13, %rax
    jge     .zero_y_done
    movq    %rax, %rcx
    movq    $0, (%rbp, %rcx, 8)
    incq    %rax
    jmp     .zero_y
.zero_y_done:

    # for i in 0..m-1:
    #   sum = dot(A[i,:], x)
    #   tmp[i] = sum
    #   for j in 0..n-1: y[j] += A[i*n+j] * sum

    xorq    %r8, %r8        # i = 0
.row_loop:
    cmpq    %r12, %r8
    jge     .row_loop_done

    movq    %r8, %rax
    imulq   %r13, %rax      # i*n
    leaq    (%r14, %rax, 8), %r9   # pointer to A[i,0]

    # compute dot product A[i,:] . x  using AVX2
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx      # j = 0
    movq    %r13, %r10
    andq    $-4, %r10        # n rounded down to multiple of 4

.dot_vec_loop:
    cmpq    %r10, %rcx
    jge     .dot_vec_done
    vmovupd (%r9, %rcx, 8), %ymm1
    vmovupd (%r15, %rcx, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rcx
    jmp     .dot_vec_loop
.dot_vec_done:

    # horizontal sum of ymm0 into scalar xmm3
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm0, %xmm3   # xmm3 = partial sum

.dot_scalar_loop:
    cmpq    %r13, %rcx
    jge     .dot_scalar_done
    vmovsd  (%r9, %rcx, 8), %xmm1
    vmovsd  (%r15, %rcx, 8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    incq    %rcx
    jmp     .dot_scalar_loop
.dot_scalar_done:

    # store sum into tmp[i]
    vmovsd  %xmm3, (%rbx, %r8, 8)

    # broadcast sum into ymm4 for vectorized accumulation
    vmovddup %xmm3, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm4

    xorq    %rcx, %rcx       # j = 0
.col_vec_loop:
    cmpq    %r10, %rcx
    jge     .col_vec_done
    vmovupd (%r9, %rcx, 8), %ymm1          # A[i, j..j+3]
    vmovupd (%rbp, %rcx, 8), %ymm2         # y[j..j+3]
    vmulpd  %ymm1, %ymm4, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rbp, %rcx, 8)
    addq    $4, %rcx
    jmp     .col_vec_loop
.col_vec_done:

.col_scalar_loop:
    cmpq    %r13, %rcx
    jge     .col_scalar_done
    vmovsd  (%r9, %rcx, 8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vmovsd  (%rbp, %rcx, 8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbp, %rcx, 8)
    incq    %rcx
    jmp     .col_scalar_loop
.col_scalar_done:

    incq    %r8
    jmp     .row_loop

.row_loop_done:

    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size atax, .-atax
