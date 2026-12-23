    .text
    .globl trmm
    .type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
# Computes B = alpha * A^T * B, where A is unit lower triangular.

trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Save alpha
    vmovsd  %xmm0, -8(%rbp)

    # For each column j of B (0 <= j < n):
    #   For each row i (from m-1 down to 0):
    #     sum = alpha * B[i][j]
    #     for k = i+1 to m-1:
    #         sum += alpha * A[k][i] * B[k][j]
    #     B[i][j] = sum
    #
    # We process columns one at a time. For each column,
    # we loop over i from m-1 to 0 (since we need values B[k][j] for k>i).

    xorl    %r15d, %r15d            # j = 0
.Lcol_loop:
    cmpq    %rsi, %r15              # if j >= n, done
    jge     .Ldone

    # Pointer to B base
    movq    %rcx, %rbx              # rbx = B base (will not change)

    # For each row i, loop
    movq    %rdi, %r12              # r12 = m
    subq    $1, %r12                # i = m-1

.Lrow_loop:
    # Compute address of B[i][j] = B + (i*n + j)*8
    movq    %r12, %rax              # i
    imulq   %rsi, %rax              # i*n
    addq    %r15, %rax              # i*n + j
    leaq    (%rbx,%rax,8), %r13     # r13 = &B[i][j]

    # Load alpha * B[i][j]
    vmovsd  -8(%rbp), %xmm5         # alpha
    vmovsd  (%r13), %xmm0           # B[i][j]
    vmulsd  %xmm5, %xmm0, %xmm0     # xmm0 = alpha * B[i][j]

    # Inner loop over k = i+1 .. m-1
    movq    %r12, %r14              # k = i+1
    addq    $1, %r14

.Linner:
    cmpq    %rdi, %r14              # if k >= m, exit inner
    jge     .Linner_done

    # Compute address A[k][i] = A + (k*m + i)*8
    movq    %r14, %rax              # k
    imulq   %rdi, %rax              # k*m
    addq    %r12, %rax              # k*m + i
    leaq    (%rdx,%rax,8), %r8      # r8 = &A[k][i]

    # Compute address B[k][j] = B + (k*n + j)*8
    movq    %r14, %rax              # k
    imulq   %rsi, %rax              # k*n
    addq    %r15, %rax              # k*n + j
    leaq    (%rbx,%rax,8), %r9      # r9 = &B[k][j]

    # acc += alpha * A[k][i] * B[k][j]
    vmovsd  (%r8), %xmm1            # A[k][i]
    vmulsd  %xmm5, %xmm1, %xmm1     # alpha * A[k][i]
    vmovsd  (%r9), %xmm2            # B[k][j]
    vfmadd231sd %xmm2, %xmm1, %xmm0 # xmm0 += xmm1 * xmm2

    incq    %r14
    jmp     .Linner
.Linner_done:

    # Store result back to B[i][j]
    vmovsd  %xmm0, (%r13)

    # Move to next i (decrement)
    decq    %r12
    jnl     .Lrow_loop              # if i >= 0, continue

    # Next column
    incq    %r15
    jmp     .Lcol_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmm, .-trmm
