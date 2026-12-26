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

    # Save alpha and beta to stack (after the pushed registers)
    # After 6 pushes, rsp points to r15. We'll store alpha at 48(%rsp) and beta at 56(%rsp)
    # Actually, let's use dedicated stack slots. After 6 pushes (48 bytes), rsp is the new base.
    # Let's store alpha at 48(%rsp) and beta at 56(%rsp)
    movsd   %xmm0, 48(%rsp)    # alpha
    movsd   %xmm1, 56(%rsp)    # beta

    # Save pointer arguments to callee-saved registers
    mov     %rdi, %r12        # n
    mov     %rsi, %r13        # A base
    mov     %rdx, %r14        # B base
    mov     %rcx, %r15        # tmp base
    mov     %r8, %rbx         # x base
    # y base: we need to save r9, but we can use another register
    # Let's use %r14 for B, so we need another for y
    # Actually, let me recount: we have r12, r13, r14, r15, rbx
    # We need: n, A, B, tmp, x, y
    # That's 6 things. We have r12, r13, r14, r15, rbx = 5 registers.
    # Let's save y on the stack too, or use a different approach.
    # Let's put y pointer on the stack.
    mov     %r9, 64(%rsp)     # y base

    # Outer loop: for i = 0 to n-1
    # Use %r10 as i counter (callee-saved in x86-64? No, r10 is caller-saved)
    # Actually, in System V x86-64, %r10 is caller-saved. Let's use %r11 which is also caller-saved.
    # Wait, I should use callee-saved registers for loop variables if they persist across calls,
    # but since we don't call any other functions, we can use any registers.
    # However, we already pushed r12, r13, r14, r15, rbx.
    # Let's use %r10 for i and %r11 for j, and %r14 for B row pointer.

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
    lea     (%r14, %rax, 8), %rcx   # B_row pointer (use rcx as temp)

    # Initialize accumulators
    xorpd   %xmm0, %xmm0      # tmp_acc = 0.0
    xorpd   %xmm1, %xmm1      # y_acc = 0.0

    # Inner loop over j
    mov     $0, %r11          # j = 0

inner_loop:
    cmp     %r12, %r11
    jge     .Linner_end

    # Load A[i*n+j] and x[j], multiply, add to tmp_acc
    movsd   (%rax, %r11, 8), %xmm2   # A[i*n+j]
    movsd   (%rbx, %r11, 8), %xmm3   # x[j]
    mulsd   %xmm3, %xmm2            # A[i*n+j] * x[j]
    addsd   %xmm2, %xmm0            # tmp_acc += A[i*n+j] * x[j]

    # Load B[i*n+j] and x[j], multiply, add to y_acc
    movsd   (%rcx, %r11, 8), %xmm2   # B[i*n+j]
    movsd   (%rbx, %r11, 8), %xmm3   # x[j]
    mulsd   %xmm3, %xmm2            # B[i*n+j] * x[j]
    addsd   %xmm2, %xmm1            # y_acc += B[i*n+j] * x[j]

    inc     %r11
    jmp     inner_loop

.Linner_end:
    # Compute y[i] = alpha * tmp_acc + beta * y_acc
    # Load alpha and beta from stack
    movsd   48(%rsp), %xmm2     # alpha
    movsd   56(%rsp), %xmm3     # beta

    # Compute alpha * tmp_acc
    movsd   %xmm0, %xmm4
    mulsd   %xmm2, %xmm4        # alpha * tmp_acc

    # Compute beta * y_acc
    mulsd   %xmm3, %xmm1        # beta * y_acc

    # y[i] = alpha * tmp_acc + beta * y_acc
    addsd   %xmm4, %xmm1        # xmm1 = alpha*tmp_acc + beta*y_acc

    # Store to y[i]
    mov     64(%rsp), %rax      # y base
    lea     (%rax, %r10, 8), %rax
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
