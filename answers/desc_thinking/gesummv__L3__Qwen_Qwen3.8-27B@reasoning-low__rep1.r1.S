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

    # Save alpha and beta to stack (we need them for every row)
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
    vpxor %ymm2, %ymm2, %ymm2
    vpxor %ymm3, %ymm3, %ymm3

    # Set up inner loop pointers
    mov %rax, %r8           # r8  = A row pointer
    mov %rcx, %r9           # r9  = B row pointer
    mov %r15, %rsi          # rsi = x pointer
    mov %r12, %rdi          # rdi = n

    # Main inner loop: 8 doubles at a time
    mov %rdi, %r11
    shr $3, %r11            # r11 = n / 8

.Linner8:
    test %r11, %r11
    jz .Linner_rem

    vmovupd (%r8), %ymm4
    vmovupd (%rsi), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd (%r9), %ymm6
    vmulpd  %ymm5, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3

    add $64, %r8
    add $64, %r9
    add $64, %rsi
    dec %r11
    jmp .Linner8

.Linner_rem:
    # Handle remaining n%8 elements (scalar)
    mov %r12, %rdi
    and $7, %rdi            # rdi = n % 8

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
    # Horizontal sum of ymm2 -> low 64 bits of xmm2
    vextractf128 $1, %ymm2, %xmm7
    vaddpd       %xmm7, %xmm2, %xmm2
    vshufpd $0x4E, %xmm2, %xmm2, %xmm7
    vaddpd       %xmm7, %xmm2, %xmm2
    vshufpd $0x01, %xmm2, %xmm2, %xmm7
    vaddpd       %xmm7, %xmm2, %xmm2

    # Horizontal sum of ymm3 -> low 64 bits of xmm3
    vextractf128 $1, %ymm3, %xmm7
    vaddpd       %xmm7, %xmm3, %xmm3
    vshufpd $0x4E, %xmm3, %xmm3, %xmm7
    vaddpd       %xmm7, %xmm3, %xmm3
    vshufpd $0x01, %xmm3, %xmm3, %xmm7
    vaddpd       %xmm7, %xmm3, %xmm3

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
    vzeroupper
    add $16, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size gesummv, .-gesummv
