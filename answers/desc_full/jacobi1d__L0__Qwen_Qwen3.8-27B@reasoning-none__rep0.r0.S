    .text
    .globl jacobi1d
    .type jacobi1d, @function

    # 1/3.0 in double precision
    # IEEE 754: 0x3FD5555555555555
    .section .rodata
    .align 8
.Lone_third:
    .quad 0x3FD5555555555555

    .section .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # tsteps in %rdi
    # n in %rsi
    # A in %rdx
    # B in %rcx

    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r8
    pushq %r9
    pushq %r10
    pushq %r11
    pushq %rax

    movq %rdi, %r12    # tsteps
    movq %rsi, %r13    # n
    movq %rdx, %r14    # A
    movq %rcx, %r15    # B

    testq %r12, %r12
    jle .done

.Louter:
    # Compute inner_count = n - 2
    leaq -2(%r13), %r8    # r8 = n - 2

    testq %r8, %r8
    jle .skip_inners

    # Inner loop 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 for i = 1 to n-2
    movq $1, %r9          # i = 1

.Linner1:
    # rax = A + i*8
    leaq (, %r9, 8), %rax
    addq %r14, %rax

    movsd -8(%rax), %xmm0     # A[i-1]
    movsd (%rax), %xmm1        # A[i]
    addsd %xmm0, %xmm1
    movsd 8(%rax), %xmm2       # A[i+1]
    addsd %xmm2, %xmm1

    # Multiply by 1/3
    movsd .Lone_third(%rip), %xmm3
    mulsd %xmm3, %xmm1

    # Store to B[i]
    leaq (, %r9, 8), %rax
    addq %r15, %rax
    movsd %xmm1, (%rax)

    incq %r9
    decq %r8
    jg .Linner1

    # Inner loop 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 for i = 1 to n-2
    leaq -2(%r13), %r8    # r8 = n - 2
    movq $1, %r9          # i = 1

.Linner2:
    # rax = B + i*8
    leaq (, %r9, 8), %rax
    addq %r15, %rax

    movsd -8(%rax), %xmm0     # B[i-1]
    movsd (%rax), %xmm1        # B[i]
    addsd %xmm0, %xmm1
    movsd 8(%rax), %xmm2       # B[i+1]
    addsd %xmm2, %xmm1

    movsd .Lone_third(%rip), %xmm3
    mulsd %xmm3, %xmm1

    # Store to A[i]
    leaq (, %r9, 8), %rax
    addq %r14, %rax
    movsd %xmm1, (%rax)

    incq %r9
    decq %r8
    jg .Linner2

    decq %r12
    jg .Louter
    jmp .done

.skip_inners:
    decq %r12
    jg .Louter

.done:
    popq %rax
    popq %r11
    popq %r10
    popq %r9
    popq %r8
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size jacobi1d, .-jacobi1d
