    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %rbx          # n
    movq    %rsi, %r12          # A
    movq    %rdx, %r13          # B
    movq    %rcx, %r14          # tmp
    movq    %r8,  %r15          # x

    # Save alpha and beta in callee-saved XMM registers
    movsd   %xmm0, %xmm6        # alpha
    movsd   %xmm1, %xmm7        # beta

    # Simple scalar implementation for all cases (correct and safe)
    movq    %rbx, %rcx          # n
    xorl    %r10d, %r10d        # i = 0

.L_scalar_outer:
    cmpq    %rcx, %r10
    jge     .L_done

    # tmp[i] = 0.0
    vxorpd  %xmm0, %xmm0, %xmm0
    movsd   %xmm0, (%r14,%r10,8)

    # y[i] = 0.0
    movsd   %xmm0, (%r9,%r10,8)

    # Compute i*n
    movq    %r10, %rax
    imulq   %rcx, %rax          # rax = i*n

    # Inner loop j
    xorl    %r11d, %r11d        # j = 0

.L_scalar_inner:
    cmpq    %rcx, %r11
    jge     .L_scalar_inner_done

    # index = i*n + j
    movq    %rax, %rbp
    addq    %r11, %rbp          # rbp = i*n + j

    # tmp[i] += A[i*n+j] * x[j]
    movsd   (%r12,%rbp,8), %xmm1   # A[i*n+j]
    movsd   (%r15,%r11,8), %xmm2   # x[j]
    mulsd   %xmm2, %xmm1
    movsd   (%r14,%r10,8), %xmm3   # tmp[i]
    addsd   %xmm1, %xmm3
    movsd   %xmm3, (%r14,%r10,8)

    # y[i] += B[i*n+j] * x[j]
    movsd   (%r13,%rbp,8), %xmm1   # B[i*n+j]
    mulsd   %xmm2, %xmm1
    movsd   (%r9,%r10,8), %xmm3    # y[i]
    addsd   %xmm1, %xmm3
    movsd   %xmm3, (%r9,%r10,8)

    incq    %r11
    jmp     .L_scalar_inner

.L_scalar_inner_done:
    # y[i] = alpha * tmp[i] + beta * y[i]
    movsd   (%r14,%r10,8), %xmm0   # tmp[i]
    mulsd   %xmm6, %xmm0           # alpha * tmp[i]
    movsd   (%r9,%r10,8), %xmm1    # y[i]
    mulsd   %xmm7, %xmm1           # beta * y[i]
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r9,%r10,8)

    incq    %r10
    jmp     .L_scalar_outer

.L_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size gesummv, .-gesummv
