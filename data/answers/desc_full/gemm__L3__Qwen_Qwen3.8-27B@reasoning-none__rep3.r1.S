    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
#
# System V calling convention:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   xmm0 = alpha
#   xmm1 = beta
#   rcx = C
#   r8  = A
#   r9  = B
#
# We need to compute: C = alpha * (A * B) + beta * C
# where A is ni x nk, B is nk x nj, C is ni x nj, all row-major.

gemm:
    # Save callee-saved registers we'll use
    pushq %rbx
    pushq %r10
    pushq %r11
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save original values
    # r11 = ni, r12 = nj, r13 = nk
    movq %rdi, %r11   # r11 = ni
    movq %rsi, %r12   # r12 = nj
    movq %rdx, %r13   # r13 = nk

    # r8 = A, r9 = B, rcx = C
    # xmm0 = alpha, xmm1 = beta

    # i = 0
    xorq %rax, %rax

.L_loop_i:
    # Check if i >= ni
    cmpq %r11, %rax
    jge .L_done

    # j = 0
    xorq %rbx, %rbx

.L_loop_j:
    # Check if j >= nj
    cmpq %r12, %rbx
    jge .L_next_i

    # sum = 0.0
    xorpd %xmm2, %xmm2

    # k = 0
    xorq %r10, %r10

.L_loop_k:
    # Check if k >= nk
    cmpq %r13, %r10
    jge .L_end_k

    # Compute A[i][k] = A + i*nk + k
    # rax = i, r13 = nk, r10 = k, r8 = A

    # Compute offset = i * nk + k
    movq %rax, %r14      # r14 = i
    imulq %r13, %r14     # r14 = i * nk
    addq %r10, %r14      # r14 = i * nk + k

    # Load A[i][k]
    leaq 0(%r8, %r14, 8), %r15  # r15 = A + (i*nk+k) * 8
    movlpd (%r15), %xmm3          # xmm3 = A[i][k]

    # Compute B[k][j] = B + k*nj + j
    # k*nj + j: r10 * r12 + rbx
    movq %r10, %r14     # r14 = k
    imulq %r12, %r14    # r14 = k * nj
    addq %rbx, %r14     # r14 = k * nj + j

    leaq 0(%r9, %r14, 8), %r15  # r15 = B + (k*nj+j) * 8
    movlpd (%r15), %xmm4          # xmm4 = B[k][j]

    # sum += A[i][k] * B[k][j]
    mulpd %xmm4, %xmm3            # xmm3 = A[i][k] * B[k][j]
    addpd %xmm3, %xmm2            # xmm2 = sum + A[i][k]*B[k][j]

    # k++
    incq %r10
    jmp .L_loop_k

.L_end_k:
    # Now compute C[i][j] = alpha * sum + beta * C[i][j]
    # C[i][j] = C + i*nj + j
    movq %rax, %r14     # r14 = i
    imulq %r12, %r14    # r14 = i * nj
    addq %rbx, %r14     # r14 = i * nj + j

    leaq 0(%rcx, %r14, 8), %r15  # r15 = C + (i*nj+j) * 8

    # Load current C[i][j]
    movlpd (%r15), %xmm5            # xmm5 = C[i][j]

    # result = alpha * sum + beta * C[i][j]
    # = alpha * xmm2 + beta * xmm5

    mulpd %xmm0, %xmm2              # xmm2 = alpha * sum
    mulpd %xmm1, %xmm5              # xmm5 = beta * C[i][j]
    addpd %xmm5, %xmm2              # xmm2 = alpha*sum + beta*C[i][j]

    # Store result back to C[i][j]
    movlpd %xmm2, (%r15)

    # j++
    incq %rbx
    jmp .L_loop_j

.L_next_i:
    # i++
    incq %rax
    jmp .L_loop_i

.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %r11
    popq %r10
    popq %rbx
    ret

    .size gemm, .-gemm
