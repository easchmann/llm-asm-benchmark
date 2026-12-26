    .globl axpy
    .text
    .p2align 4

axpy:
    # void axpy(long n, double a, const double *x, double *y)
    # System V ABI:
    #   rdi = n
    #   xmm0 = a
    #   rsi = x
    #   rdx = y

    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r13

    # Save arguments
    movq %rdi, %rbx      # rbx = n
    movq %rsi, %r12      # r12 = x pointer
    movq %rdx, %r13      # r13 = y pointer
    # xmm0 holds a, we'll keep it in xmm0 throughout

    # Handle the loop:
    # while (n > 0) {
    #     y[i] = a * x[i] + y[i]
    #     i++; n--;
    # }

.Laxpy_loop:
    testq %rbx, %rbx
    je .Laxpy_done

    # Load x[i]
    movsd (%r12), %xmm1
    # Load y[i]
    movsd (%r13), %xmm2
    # Multiply: xmm1 = a * x[i]
    mulsd %xmm0, %xmm1
    # Add: xmm1 = a * x[i] + y[i]
    addsd %xmm2, %xmm1
    # Store y[i]
    movsd %xmm1, (%r13)

    # Increment pointers
    addq $8, %r12
    addq $8, %r13
    decq %rbx

    jmp .Laxpy_loop

.Laxpy_done:
    # Restore stack
    popq %r13
    popq %r12
    popq %rbx

    ret

    .section .note.GNU-stack,"",@progbits
