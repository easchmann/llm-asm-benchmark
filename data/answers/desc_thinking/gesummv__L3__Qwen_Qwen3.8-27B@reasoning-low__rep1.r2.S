    .text
    .globl gesummv
    .type gesummv, @function
    .section .note.GNU-stack, "", @progbits

gesummv:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    sub $16, %rsp

    # Save arguments
    mov %rdi, %r12      # r12 = n
    mov %rdx, %r13      # r13 = A
    mov %rsi, %r14      # r14 = B
    mov %r8,  %r15      # r15 = x
    mov %r9,  %rbx      # rbx = y

    # Save alpha and beta to stack
    movsd %xmm0, (%rsp)     # [rsp+0] = alpha
    movsd %xmm1, 8(%rsp)    # [rsp+8] = beta

    xor %r10, %r10          # r10 = i = 0

.Louter:
    cmp %r10, %r12
    jge .Ldone

    # Compute row start addresses: &A[i*n] and &B[i*n]
    mov %r12, %rax
    imul %r10, %rax
    sal $3, %rax
    add %r13, %rax          # rax = &A[i*n]

    mov %r12, %rcx
    imul %r10, %rcx
    sal $3, %rcx
    add %r14, %rcx          # rcx = &B[i*n]

    # Zero accumulators
    xorpd %xmm2, %xmm2
    xorpd %xmm3, %xmm3

    # Set up inner loop pointers
    mov %rax, %r8           # r8  = A row pointer
    mov %rcx, %r9           # r9  = B row pointer
    mov %r15, %rsi          # rsi = x pointer
    mov %r12, %rdi          # rdi = n

    # Main inner loop: 2 doubles at a time
    mov %rdi, %r11
    shr $1, %r11            # r11 = n / 2

.Linner2:
    test %r11, %r11
    jz .Linner_rem

    movupd (%r8), %xmm4
    movupd (%rsi), %xmm5
    mulpd  %xmm5, %xmm4
    addpd  %xmm4, %xmm2

    movupd (%r9), %xmm6
    mulpd  %xmm5, %xmm6
    addpd  %xmm6, %xmm3

    add $16, %r8
    add $16, %r9
    add $16, %rsi
    dec %r11
    jmp .Linner2

.Linner_rem:
    # Handle remaining n%2 element (scalar)
    mov %r12, %rdi
    and $1, %rdi            # rdi = n % 2

.Linner_rem_loop:
    test %rdi, %rdi
    jz .Linner_done

    movsd (%r8),  %xmm4
    movsd (%rsi), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm2

    movsd (%r9),  %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm3

    add $8, %r8
    add $8, %r9
    add $8, %rsi
    dec %rdi
    jmp .Linner_rem_loop

.Linner_done:
    # Horizontal sum of xmm2: [a,b] -> a+b in low 64 bits
    movhlps %xmm2, %xmm7
    addpd   %xmm7, %xmm2

    # Horizontal sum of xmm3: [c,d] -> c+d in low 64 bits
    movhlps %xmm3, %xmm7
    addpd   %xmm7, %xmm3

    # y[i] = alpha * dotA + beta * dotB
    movsd (%rsp),  %xmm4
    mulsd %xmm2,   %xmm4       # xmm4 = alpha * dotA
    movsd 8(%rsp), %xmm5
    mulsd %xmm3,   %xmm5       # xmm5 = beta * dotB
    addsd %xmm5,   %xmm4       # xmm4 = alpha*dotA + beta*dotB
    movsd %xmm4, (%rbx)        # store y[i]
    add $8, %rbx

    inc %r10
    jmp .Louter

.Ldone:
    add $16, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size gesummv, .-gesummv
