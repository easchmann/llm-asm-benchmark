    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp

    # Save alpha and beta on stack
    movsd %xmm0, 0(%rsp)       # alpha
    movsd %xmm1, 8(%rsp)       # beta

    # Register assignments
    mov %r9, %rbp              # rbp = y
    mov %rdi, %r12             # r12 = n
    mov %rsi, %r13             # r13 = A
    mov %rdx, %r14             # r14 = B
    mov %rcx, %r15             # r15 = tmp
    mov %r8, %rbx              # rbx = x

    # Row stride in bytes = n * 8
    mov %r12, %r11
    shl $3, %r11               # r11 = n*8

    # ============ Phase 1: tmp[i] = A[i] · x ============
    mov %r13, %rsi             # rsi = current row base in A
    mov %r15, %rdx             # rdx = tmp pointer
    mov %r12, %rax             # rax = rows remaining

.p1_row:
    test %rax, %rax
    jz .p2_start

    vxorpd %ymm0, %ymm0, %ymm0   # accumulator = 0
    xorpd %xmm1, %xmm1            # tail accumulator = 0
    mov %rsi, %rcx             # rcx = row walk pointer
    mov %rbx, %r8              # r8 = x walk pointer

    # 4-wide vector loop (n/4 iterations)
    mov %r12, %r10
    shr $2, %r10
.p1_vec:
    test %r10, %r10
    jz .p1_tail
    vmovupd (%rcx), %ymm2
    vmulpd (%r8), %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $32, %rcx
    addq $32, %r8
    decq %r10
    jmp .p1_vec

    # Scalar tail (n%4 iterations)
.p1_tail:
    mov %r12, %r9
    and $3, %r9
    test %r9, %r9
    jz .p1_store
.p1_tail_it:
    vmovsd (%rcx), %xmm2
    vmulsd (%r8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    addq $8, %rcx
    addq $8, %r8
    decq %r9
    jnz .p1_tail_it

    # Add tail to accumulator (low element only)
    vmovsd %xmm1, %ymm1        # ymm1 = [tail, 0, 0, 0]
    vaddpd %ymm1, %ymm0, %ymm0 # add tail to lane 0

    # Horizontal sum of ymm0 lanes -> scalar
.p1_store:
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [c, d]
    vextractf128 $0, %ymm0, %xmm2   # xmm2 = [a, b]
    vaddpd %xmm1, %xmm2, %xmm2      # xmm2 = [a+c, b+d]
    haddpd %xmm2, %xmm2             # xmm2[0] = a+b+c+d
    movsd %xmm2, (%rdx)            # tmp[i] = result

    addq %r11, %rsi                # advance to next row
    addq $8, %rdx                  # advance tmp pointer
    decq %rax
    jmp .p1_row

.p2_start:
    # ============ Phase 2: y[i] = alpha*tmp[i] + beta*(B[i]·x) ============
    mov %r14, %rsi             # rsi = B row pointer
    mov %r15, %rdx             # rdx = tmp pointer
    mov %rbp, %rcx             # rcx = y pointer
    mov %r12, %rax             # rax = rows remaining

    movsd 0(%rsp), %xmm4      # xmm4 = alpha
    movsd 8(%rsp), %xmm5      # xmm5 = beta

.p2_row:
    test %rax, %rax
    jz .done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulator = 0
    xorpd %xmm1, %xmm1            # tail accumulator = 0
    mov %rsi, %r8              # r8 = B row walk
    mov %rbx, %r10             # r10 = x walk

    # 4-wide vector loop
    mov %r12, %r9
    shr $2, %r9
.p2_vec:
    test %r9, %r9
    jz .p2_tail
    vmovupd (%r8), %ymm2
    vmulpd (%r10), %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $32, %r8
    addq $32, %r10
    decq %r9
    jmp .p2_vec

    # Scalar tail
.p2_tail:
    mov %r12, %r11
    and $3, %r11
    test %r11, %r11
    jz .p2_combine
.p2_tail_it:
    vmovsd (%r8), %xmm2
    vmulsd (%r10), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    addq $8, %r8
    addq $8, %r10
    decq %r11
    jnz .p2_tail_it

    # Add tail to accumulator (low element only)
    vmovsd %xmm1, %ymm1        # ymm1 = [tail, 0, 0, 0]
    vaddpd %ymm1, %ymm0, %ymm0 # add tail to lane 0

    # Combine: y[i] = alpha * tmp[i] + beta * (B[i]·x)
.p2_combine:
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [c, d]
    vextractf128 $0, %ymm0, %xmm2   # xmm2 = [a, b]
    vaddpd %xmm1, %xmm2, %xmm2      # xmm2 = [a+c, b+d]
    haddpd %xmm2, %xmm2             # xmm2[0] = B[i]·x

    movsd (%rdx), %xmm3            # tmp[i]
    vmulsd %xmm4, %xmm3, %xmm3     # alpha * tmp[i]
    vmulsd %xmm5, %xmm2, %xmm2     # beta * (B[i]·x)
    vaddsd %xmm2, %xmm3, %xmm3     # sum
    movsd %xmm3, (%rcx)            # y[i]

    # Advance pointers
    mov %r12, %r11
    shl $3, %r11
    addq %r11, %rsi
    addq $8, %rdx
    addq $8, %rcx
    decq %rax
    jmp .p2_row

.done:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
