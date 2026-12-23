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
    # Save args we need across calls
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %r12      # m
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A
    movq    %rcx, %r15      # x
    movq    %r8,  %rbp      # y
    movq    %r9,  %rbx      # tmp

    # --- Step 1: zero y (length n) ---
    xorq    %rcx, %rcx
    vxorpd  %xmm0, %xmm0, %xmm0
.zero_y_loop:
    cmpq    %r13, %rcx
    jge     .zero_y_done
    movsd   %xmm0, (%rbp, %rcx, 8)
    incq    %rcx
    jmp     .zero_y_loop
.zero_y_done:

    # --- Step 2: for each row i in [0, m): compute dot = A[i,:] . x, store in tmp[i],
    #     then accumulate y += dot * A[i,:]  ---
    xorq    %r8, %r8        # i = 0
.row_loop:
    cmpq    %r12, %r8
    jge     .row_loop_done

    # row pointer = A + i*n*8
    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%r14, %rax, 8), %r9    # r9 = row pointer

    # --- compute dot product of row with x, length n ---
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator for vectorized part
    xorq    %rcx, %rcx              # j = 0

    movq    %r13, %r10
    andq    $-4, %r10               # n rounded down to multiple of 4

.dot_vec_loop:
    cmpq    %r10, %rcx
    jge     .dot_vec_done
    vmovupd (%r9, %rcx, 8), %ymm1
    vmovupd (%r15, %rcx, 8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $4, %rcx
    jmp     .dot_vec_loop
.dot_vec_done:

    # horizontal sum of ymm0 into xmm0 scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0      # xmm0[0] = sum

    # scalar remainder
.dot_scalar_loop:
    cmpq    %r13, %rcx
    jge     .dot_scalar_done
    vmovsd  (%r9, %rcx, 8), %xmm2
    vmovsd  (%r15, %rcx, 8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rcx
    jmp     .dot_scalar_loop
.dot_scalar_done:

    # store dot into tmp[i]
    vmovsd  %xmm0, (%rbx, %r8, 8)

    # broadcast dot to ymm for the accumulation step
    vmovddup %xmm0, %xmm4
    vinsertf128 $1, %xmm4, %ymm4, %ymm4    # ymm4 = [dot,dot,dot,dot]

    # --- accumulate y += dot * row (vectorized) ---
    xorq    %rcx, %rcx
.acc_vec_loop:
    cmpq    %r10, %rcx
    jge     .acc_vec_done
    vmovupd (%r9, %rcx, 8), %ymm1          # row chunk
    vmovupd (%rbp, %rcx, 8), %ymm2         # y chunk
    vfmadd231pd %ymm4, %ymm1, %ymm2        # y += dot * row
    vmovupd %ymm2, (%rbp, %rcx, 8)
    addq    $4, %rcx
    jmp     .acc_vec_loop
.acc_vec_done:

    # scalar remainder for accumulation
.acc_scalar_loop:
    cmpq    %r13, %rcx
    jge     .acc_scalar_done
    vmovsd  (%r9, %rcx, 8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rbp, %rcx, 8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbp, %rcx, 8)
    incq    %rcx
    jmp     .acc_scalar_loop
.acc_scalar_done:

    incq    %r8
    jmp     .row_loop

.row_loop_done:

    vzeroupper
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size atax, .-atax
