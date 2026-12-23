    .text
    .globl trmv
    .type trmv, @function
trmv:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: rdi = n, rsi = L, rdx = x, rcx = y
    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # L
    movq    %rdx, %r14          # x
    movq    %rcx, %r15          # y

    xorq    %rbx, %rbx          # i = 0
.Louter:
    cmpq    %r12, %rbx
    jge     .Ldone

    # Compute i*n
    movq    %rbx, %rax
    imulq   %r12, %rax          # rax = i * n

    # Base address of row i: L + i*n*8
    leaq    (%r13, %rax, 8), %r9

    # sum = 0.0
    xorpd   %xmm0, %xmm0        # SSE2 zero

    xorq    %rcx, %rcx          # j = 0
.Linner:
    cmpq    %rbx, %rcx
    ja      .Linner_done        # if j > i, exit inner loop

    # sum += L[i*n + j] * x[j]
    movsd   (%r9, %rcx, 8), %xmm1
    mulsd   (%r14, %rcx, 8), %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    jmp     .Linner

.Linner_done:
    # Store result: y[i] = sum
    movsd   %xmm0, (%r15, %rbx, 8)

    incq    %rbx
    jmp     .Louter

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size trmv, .-trmv
.section .note.GNU-stack,"",@progbits
