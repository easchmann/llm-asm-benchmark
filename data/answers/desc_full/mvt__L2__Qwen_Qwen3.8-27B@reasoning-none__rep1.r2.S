    .text
    .globl mvt
    .type mvt, @function

mvt:
    # void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
    #
    # System V calling convention (x86-64):
    #   %rdi = n
    #   %rsi = x1
    #   %rdx = x2
    #   %rcx = y_1
    #   %r8  = y_2
    #   %r9  = A

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx      # n
    movq    %rsi, %r12      # x1
    movq    %rdx, %r13      # x2
    movq    %rcx, %r14      # y_1
    movq    %r8,  %r15      # y_2
    # A is in %r9, but we'll use %rax for A base in loops

    testq   %rbx, %rbx
    je      .Lend

    # --- Compute x1 += A * y_1 ---
    # For each row i: x1[i] += dot(A[i,:], y_1)
    movq    $0, %rax         # i
.Lrow_loop:
    cmpq    %rbx, %rax
    je      .Lrow_done

    # Compute dot product of row i of A with y_1
    movq    %rax, %r10
    imulq   %rbx, %r10
    leaq    (,%r10,8), %r10
    leaq    (%r9,%r10), %r10     # r10 = pointer to A[i*n]

    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx
.Linner1:
    cmpq    %rbx, %rcx
    jge     .Linner1_done
    movsd   (%r10,%rcx,8), %xmm1
    movsd   (%r14,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Linner1
.Linner1_done:

    # Add the dot product to x1[i]
    addsd   %xmm0, (%r12,%rax,8)
    incq    %rax
    jmp     .Lrow_loop
.Lrow_done:

    # --- Compute x2 += A^T * y_2 ---
    # For each column j: x2[j] += dot(column j of A, y_2)
    movq    $0, %rax
.Lcol_loop:
    cmpq    %rbx, %rax
    je      .Lcol_done

    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx
.Linner2:
    cmpq    %rbx, %rcx
    jge     .Linner2_done
    movq    %rcx, %r10
    imulq   %rbx, %r10
    addq    %rax, %r10
    movsd   (%r9,%r10,8), %xmm1
    movsd   (%r15,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Linner2
.Linner2_done:

    # Add the dot product to x2[j]
    addsd   %xmm0, (%r13,%rax,8)
    incq    %rax
    jmp     .Lcol_loop
.Lcol_done:

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size mvt, .-mvt
