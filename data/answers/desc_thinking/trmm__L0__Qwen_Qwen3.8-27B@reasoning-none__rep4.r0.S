    .text
    .globl trmm
    .p2align 4
trmm:
    # Arguments:
    # %rdi = m
    # %rsi = n
    # %xmm0 = alpha
    # %rdx = A
    # %rcx = B
    #
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    #
    # Compute in-place:
    # for i in 0..m-1:
    #   for j in 0..n-1:
    #     for k in i+1..m-1:
    #       B[i*n+j] += A[k*m+i] * B[k*n+j]
    #     B[i*n+j] = alpha * B[i*n+j]

    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbp
    movq    %rsp, %rbp

    # Save alpha in %xmm0 (it's an input, may be clobbered)
    # We'll use xmm registers for computation

    movq    %rdi, %r12      # r12 = m
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B
    # %xmm0 = alpha

    # If m == 1, the inner k-loop doesn't execute, so B[i*n+j] = alpha * B[i*n+j]
    # Just multiply B by alpha and return.
    cmpq    $1, %r12
    jge     .Lhas_work      # if m >= 1 (always true), continue
    # Actually m >= 1 always per spec.

.Lhas_work:
    # Main loop over i
    movq    $0, %r11        # r11 = i

.Louter_i:
    cmpq    %r12, %r11
    je      .Ldone

    # r11 = i, 0-indexed
    # Compute base of row i of B: B + i * n
    movq    %r11, %rax
    mulq    %r13
    leaq    (%r15, %rax), %r10   # r10 = &B[i*n]

    # Now loop over j
    movq    $0, %rbx        # rbx = j
.Linner_j:
    cmpq    %r13, %rbx
    je      .Lnext_i

    # r10 = &B[i*n], rbx = j
    # Load B[i*n + j]
    movsd   (%r10, %rbx, 8), %xmm1   # xmm1 = B[i*n + j]

    # Inner loop over k from i+1 to m-1
    leaq    1(%r11), %rcx   # rcx = k start = i+1
.Linner_k:
    cmpq    %r12, %rcx
    je      .Lscale         # k == m, done with k loop

    # Compute A[k*m + i]: address = r14 + (k*m + i) * 8
    # k*m: rcx * r12
    movq    %rcx, %rax
    mulq    %r12
    addq    %r11, %rax      # rax = k*m + i
    movsd   (%r14, %rax, 8), %xmm2   # xmm2 = A[k*m + i]

    # Compute B[k*n + j]: address = r15 + (k*n + j) * 8
    movq    %rcx, %rax
    mulq    %r13
    addq    %rbx, %rax      # rax = k*n + j
    movsd   (%r15, %rax, 8), %xmm3   # xmm3 = B[k*n + j]

    # xmm1 += xmm2 * xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    incq    %rcx
    jmp     .Linner_k

.Lscale:
    # xmm1 = alpha * xmm1
    mulsd   %xmm0, %xmm1

    # Store back to B[i*n + j]
    movsd   %xmm1, (%r10, %rbx, 8)

    incq    %rbx
    jmp     .Linner_j

.Lnext_i:
    incq    %r11
    jmp     .Louter_i

.Ldone:
    popq    %rbp
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .section .note.GNU-stack,"",@progbits
