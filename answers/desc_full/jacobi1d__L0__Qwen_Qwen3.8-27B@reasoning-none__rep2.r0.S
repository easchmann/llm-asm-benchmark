    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r14      # r14 = tsteps
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r12      # r12 = A
    mov %rcx, %r15      # r15 = B

    # n_inner = n - 2
    mov %r13, %r10
    sub $2, %r10

    test %r10, %r10
    jle .Ldone

.Louter:
    # Inner loop 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # i = 1 .. n-2
    # A[i-1]: start at A[0], A[i]: start at A[1], A[i+1]: start at A[2]
    # B[i]: start at B[1]

    lea 0(%r12), %rax
    lea 8(%r12), %rbx
    lea 16(%r12), %r8
    lea 8(%r15), %r9

    mov %r10, %rcx
    test %rcx, %rcx
    jle .Linner1_done

.Linner1:
    movsd (%rax), %xmm0
    movsd (%rbx), %xmm1
    movsd (%r8),  %xmm2

    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd .LC0, %xmm0

    movsd %xmm0, (%r9)

    add $8, %rax
    add $8, %rbx
    add $8, %r8
    add $8, %r9

    dec %rcx
    jne .Linner1

.Linner1_done:
    # Inner loop 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    # i = 1 .. n-2
    # B[i-1]: start at B[0], B[i]: start at B[1], B[i+1]: start at B[2]
    # A[i]: start at A[1]

    lea 0(%r15), %rax
    lea 8(%r15), %rbx
    lea 16(%r15), %r8
    lea 8(%r12), %r9

    mov %r10, %rcx
    test %rcx, %rcx
    jle .Linner2_done

.Linner2:
    movsd (%rax), %xmm0
    movsd (%rbx), %xmm1
    movsd (%r8),  %xmm2

    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd .LC0, %xmm0

    movsd %xmm0, (%r9)

    add $8, %rax
    add $8, %rbx
    add $8, %r8
    add $8, %r9

    dec %rcx
    jne .Linner2

.Linner2_done:
    dec %r14
    jne .Louter

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .section .rodata
    .align 8
.LC0:
    .quad 0x3FD5555555555555    # 1/3.0

    .section .text
    .size jacobi1d, .-jacobi1d
