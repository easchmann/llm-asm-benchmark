    .file   "prefix_sum.s"
    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    # System V calling convention:
    # rdi = n
    # rsi = a
    # rdx = out

    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r14        # r14 = n
    movq    %rsi, %r12        # r12 = a
    movq    %rdx, %r13        # r13 = out
    xorl    %ebx, %ebx        # rbx = 0, running sum s

    # Check if n == 0 (spec says n >= 1, but be safe)
    cmpq    $0, %r14
    je      .Ldone

.Lloop:
    # Load a[i]
    movq    (%r12), %rax
    # s += a[i]
    addq    %rax, %rbx
    # out[i] = s
    movq    %rbx, (%r13)
    # Advance pointers
    addq    $8, %r12
    addq    $8, %r13
    decq    %r14
    jnz     .Lloop

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size prefix_sum, .-prefix_sum
