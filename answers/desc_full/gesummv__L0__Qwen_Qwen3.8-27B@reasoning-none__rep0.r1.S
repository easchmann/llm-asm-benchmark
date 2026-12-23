    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
    # System V calling convention:
    # %rdi = n
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rsi = A
    # %rdx = B
    # %rcx = tmp
    # %r8 = x
    # %r9 = y

    # Save callee-saved registers
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %rsp, %rbp

    # Save alpha and beta to stack
    movsd   %xmm0, 40(%rsp)    # alpha
    movsd   %xmm1, 48(%rsp)    # beta

    # Save pointer arguments to callee-saved registers
    mov     %rdi, %r12        # n
    mov     %rsi, %r13        # A base
    mov     %rdx, %r14        # B base
    mov     %rcx, %r15        # tmp base
    mov     %r8, %rbx         # x base
    mov     %r9, %r11         # y base

    # Outer loop: for i = 0 to n-1
    mov     $0, %r10          # i = 0

outer_loop:
    cmp     %r12, %r10
    jge     .Lend

    # Compute row offsets for A and B
    # A_row = A + i * n
    # B_row = B + i * n
    mov     %r12, %rax
    imul    %r10, %rax        # rax = i * n
    lea     (%r13, %rax, 8), %rax   # A_row pointer
    lea     (%r14, %rax, 8), %rcx   # B_row pointer

    # Initialize accumulators
    xorpd   %xmm0, %xmm0      # tmp_acc = 0.0
    xorpd   %xmm1, %xmm1      # y_acc = 0.0

    # Inner loop over j
    mov     $0, %r8           # j = 0

inner_loop:
    cmp     %r12, %r8
    jge     .Linner_end

    # Load A[i*n+j] and x[j], multiply, add to tmp_acc
    movsd   (%rax, %r8, 8), %xmm2   # A[i*n+j]
    movsd   (%rbx, %r8, 8), %xmm3   # x[j]
    mulsd   %xmm3, %xmm2            # A[i*n+j] * x[j]
    addsd   %xmm2, %xmm0            # tmp_acc += A[i*n+j] * x[j]

    # Load B[i*n+j] and x[j], multiply, add to y_acc
    movsd   (%rcx, %r8, 8), %xmm2   # B[i*n+j]
    movsd   (%rbx, %r8, 8), %xmm3   # x[j]
    mulsd   %xmm3, %xmm2            # B[i*n+j] * x[j]
    addsd   %xmm2, %xmm1            # y_acc += B[i*n+j] * x[j]

    inc     %r8
    jmp     inner_loop

.Linner_end:
    # Compute y[i] = alpha * tmp_acc + beta * y_acc
    # Load alpha and beta
    movsd   40(%rsp), %xmm2     # alpha
    movsd   48(%rsp), %xmm3     # beta

    # Compute alpha * tmp_acc
    movsd   %xmm0, %xmm4
    mulsd   %xmm2, %xmm4        # alpha * tmp_acc

    # Compute beta * y_acc
    mulsd   %xmm3, %xmm1        # beta * y_acc

    # y[i] = alpha * tmp_acc + beta * y_acc
    addsd   %xmm4, %xmm1        # xmm1 = alpha*tmp_acc + beta*y_acc

    # Store to y[i]
    lea     (%r11, %r10, 8), %rax
    movsd   %xmm1, (%rax)

    # Store tmp[i] = tmp_acc (not checked, but store anyway)
    lea     (%r15, %r10, 8), %rax
    movsd   %xmm0, (%rax)

    # Next i
    inc     %r10
    jmp     outer_loop

.Lend:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %rbx
    pop     %r12
    pop     %rbp
    ret

    .size gesummv, .-gesummv
