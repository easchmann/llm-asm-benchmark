    .text
    .globl trmm
    .type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
# Computes B = alpha * A^T * B, where A is unit lower triangular.
# A^T is upper triangular with ones on diagonal.
# B_new[i][j] = alpha * (B[i][j] + sum_{k>i} A[k][i] * B[k][j])
#              = alpha * B[i][j] + sum_{k>i} (alpha*A[k][i]) * B[k][j]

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

    # rbx = B, r12 = m, r13 = n, r14 = A
    movq    %rcx, %rbx              # rbx = B base
    movq    %rdi, %r12              # r12 = m
    movq    %rsi, %r13              # r13 = n
    movq    %rdx, %r14              # r14 = A base

    # For each column j (0 <= j < n)
    xorl    %r15d, %r15d            # j = 0
.Lcol_loop:
    cmpq    %r13, %r15
    jge     .Ldone

    # For each row i from m-1 down to 0
    movq    %r12, %rax
    decq    %rax                    # i = m-1
    movq    %rax, -16(%rbp)         # save i on stack (use -16 after 8-byte alignment)
    
.Lrow_loop:
    movq    -16(%rbp), %rax         # i
    cmpq    $0, %rax
    jl      .Lnext_col

    # Compute address B[i][j] = B + (i*n + j)*8
    movq    %rax, %rcx
    imulq   %r13, %rcx              # i*n
    addq    %r15, %rcx              # i*n + j
    leaq    (%rbx,%rcx,8), %r8      # r8 = &B[i][j]

    # Load alpha * B[i][j]
    vmovsd  -8(%rbp), %xmm5         # alpha
    vmovsd  (%r8), %xmm0            # B[i][j]
    vmulsd  %xmm5, %xmm0, %xmm0     # xmm0 = alpha * B[i][j]

    # Inner loop over k = i+1 .. m-1
    movq    -16(%rbp), %rcx
    incq    %rcx                    # k = i+1
.Linner:
    cmpq    %r12, %rcx              # k < m?
    jge     .Linner_done

    # Compute A[k][i] = A + (k*m + i)*8
    movq    %rcx, %rax
    imulq   %r12, %rax              # k*m
    addq    -16(%rbp), %rax         # k*m + i
    leaq    (%r14,%rax,8), %r9      # r9 = &A[k][i]

    # Compute B[k][j] = B + (k*n + j)*8
    movq    %rcx, %rax
    imulq   %r13, %rax              # k*n
    addq    %r15, %rax              # k*n + j
    leaq    (%rbx,%rax,8), %r10     # r10 = &B[k][j]

    # acc += alpha * A[k][i] * B[k][j]
    vmovsd  (%r9), %xmm1            # A[k][i]
    vmulsd  %xmm5, %xmm1, %xmm1     # alpha * A[k][i]
    vmovsd  (%r10), %xmm2           # B[k][j]
    vfmadd231sd %xmm2, %xmm1, %xmm0 # xmm0 += xmm1 * xmm2

    incq    %rcx
    jmp     .Linner
.Linner_done:

    # Store result back to B[i][j]
    vmovsd  %xmm0, (%r8)

    # Decrement i
    movq    -16(%rbp), %rax
    decq    %rax
    movq    %rax, -16(%rbp)
    jmp     .Lrow_loop

.Lnext_col:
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
