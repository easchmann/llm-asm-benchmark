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
    movq    %rsi, %r10      # x1
    movq    %rdx, %r11      # x2
    movq    %rcx, %r12      # y_1
    movq    %r8,  %r13      # y_2
    movq    %r9,  %r14      # A

    testq   %rbx, %rbx
    je      .Lend

    # --- Compute x1 += A * y_1 ---
    # For each row i: x1[i] += dot(A[i,:], y_1)
    movq    $0, %r15
.Lrow_loop:
    cmpq    %rbx, %r15
    je      .Lrow_done

    # Compute dot product of row i of A with y_1
    movq    %r15, %rax
    imulq   %rbx, %rax
    leaq    (,%rax,8), %rax
    leaq    (%r14,%rax), %rax      # rax = pointer to A[i*n]

    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx
.Linner1:
    cmpq    %rbx, %rcx
    jge     .Linner1_done
    movsd   (%rax,%rcx,8), %xmm1
    movsd   (%r12,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Linner1
.Linner1_done:

    # Add the dot product to x1[i]
    addsd   %xmm0, (%r10,%r15,8)
    incq    %r15
    jmp     .Lrow_loop
.Lrow_done:

    # --- Compute x2 += A^T * y_2 ---
    # For each column j: x2[j] += dot(column j of A, y_2)
    movq    $0, %r15
.Lcol_loop:
    cmpq    %rbx, %r15
    je      .Lcol_done

    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx
.Linner2:
    cmpq    %rbx, %rcx
    jge     .Linner2_done
    movq    %rcx, %rax
    imulq   %rbx, %rax
    addq    %r15, %rax
    movsd   (%r14,%rax,8), %xmm1
    movsd   (%r13,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Linner2
.Linner2_done:

    # Add the dot product to x2[j]
    addsd   %xmm0, (%r11,%r15,8)
    incq    %r15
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
