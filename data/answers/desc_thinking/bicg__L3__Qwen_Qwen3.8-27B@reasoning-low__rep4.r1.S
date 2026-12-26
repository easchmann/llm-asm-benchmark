    .text
    .globl bicg
    .type bicg, @function
    .section .note.GNU-stack,"",@progbits

bicg:
    pushq %rbp
    pushq %r15
    pushq %r14
    pushq %r13
    pushq %r12
    pushq %r11
    pushq %r10
    subq $16, %rsp

    # Save arguments to callee-saved registers
    # rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, [rsp+56]=r
    movq %r9, %r10          # r10 = p
    movq 8(%rbp), %r9       # r9  = r (7th arg, on stack)
    movq %rdi, %r12         # r12 = m
    movq %rsi, %r13         # r13 = n
    movq %rdx, %r14         # r14 = A
    movq %rcx, %r15         # r15 = s
    movq %r8, %r11          # r11 = q

    xorq %rax, %rax         # i = 0
.row_loop:
    cmpq %r13, %rax
    jge .done_rows

    # Load r[i] and broadcast to all 8 lanes
    vmovsd 8(%r9, %rax, 8), %xmm5
    vmovddup %xmm5, %ymm0    # ymm0 = r[i] broadcast to 8 lanes

    # Initialize accumulators
    vpxor %ymm1, %ymm1       # vector accumulator for q[i]
    vpxor %xmm6, %xmm6       # scalar accumulator for tail

    # Compute row start pointer: &A[i*m]
    imulq %r12, %rax
    leaq 8(%r14, %rax), %rcx

    # Split m into full 8-element chunks and tail
    movq %r12, %rsi
    shrq $3, %rsi             # rsi = m / 8
    movq %r12, %rdi
    andq $7, %rdi             # rdi = m % 8
    xorq %rdx, %rdx           # rdx = byte offset within row

.inner_loop:
    testq %rsi, %rsi
    jz .tail
    decq %rsi

    # Load 8 elements of A row i
    vmovupd (%rcx, %rdx), %ymm2
    # Load 8 elements of p
    vmovupd (%r10, %rdx), %ymm3

    # s[j..j+7] += A_chunk * r[i]
    vmulpd %ymm0, %ymm2, %ymm4
    vaddpd (%r15, %rdx), %ymm4
    vmovupd %ymm4, (%r15, %rdx)

    # q_acc += A_chunk * p_chunk
    vmulpd %ymm3, %ymm2, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1

    addq $64, %rdx
    jmp .inner_loop

.tail:
    testq %rdi, %rdi
    jz .reduce_q

    xorq %rsi, %rsi
.tail_loop:
    cmpq %rdi, %rsi
    jge .reduce_q
    vmovsd (%rcx, %rdx), %xmm2       # a = A[i*m + j]
    vmulsd %xmm5, %xmm2, %xmm4       # a * r[i]
    vaddsd %xmm4, (%r15, %rdx)       # s[j] += a * r[i]
    vmovsd (%r10, %rdx), %xmm3       # p[j]
    vmulsd %xmm3, %xmm2, %xmm2       # a * p[j]
    vaddsd %xmm2, %xmm6, %xmm6       # q_scalar_acc += a * p[j]
    addq $8, %rdx
    incq %rsi
    jmp .tail_loop

.reduce_q:
    # Horizontally reduce ymm1 (8 doubles) to a scalar
    movapd %ymm1, (%rsp)
    vmovsd (%rsp), %xmm2
    vaddsd 8(%rsp), %xmm2, %xmm2
    vaddsd 16(%rsp), %xmm2, %xmm2
    vaddsd 24(%rsp), %xmm2, %xmm2
    vaddsd 32(%rsp), %xmm2, %xmm2
    vaddsd 40(%rsp), %xmm2, %xmm2
    vaddsd 48(%rsp), %xmm2, %xmm2
    vaddsd 56(%rsp), %xmm2, %xmm2

    # Add tail contribution
    vaddsd %xmm6, %xmm2, %xmm2

    # Store q[i]
    vmovsd %xmm2, 8(%r11, %rax, 8)

    incq %rax
    jmp .row_loop

.done_rows:
    vzeroupper
    addq $16, %rsp
    popq %r10
    popq %r11
    popq %r12
    popq %r13
    popq %r14
    popq %r15
    popq %rbp
    ret

.size bicg, .-bicg
