.globl gesummv
gesummv:
    # Save callee-saved registers and capture y (7th argument)
    movq 8(%rsp), %r10            # y = 8(%rsp) at entry
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    movq %r10, %rbp               # y base in %rbp

    # Preserve alpha and beta in callee-saved XMM registers? 
    # We'll use xmm8/xmm9 (they are caller-saved, but we can use them)
    # Use movsd for scalar copies (valid between XMM registers)
    movsd %xmm0, %xmm8            # alpha
    movsd %xmm1, %xmm9            # beta

    # Copy arguments to stable registers
    movq %rdi, %r12               # n
    movq %rdx, %r13               # A
    movq %rcx, %r14               # B
    movq %r9,  %rbx               # x

    xorl %edi, %edi               # i = 0
.L_row_loop:
    cmpq %r12, %rdi
    jge .L_done

    # Vector accumulators for this row
    vxorpd %ymm0, %ymm0, %ymm0    # sumA (vector)
    vxorpd %ymm1, %ymm1, %ymm1    # sumB (vector)

    # Number of 4-element groups
    movq %r12, %rax
    shrq $2, %rax
    movq %rax, %r10               # r10 = n / 4
    xorl %esi, %esi               # j = 0

.L_vector_loop:
    testq %r10, %r10
    jz .L_scalar_start

    vmovupd (%r13,%rsi,8), %ymm2  # A[i][j..j+3]
    vmovupd (%r14,%rsi,8), %ymm3  # B[i][j..j+3]
    vmovupd (%rbx,%rsi,8), %ymm4  # x[j..j+3]

    vmulpd %ymm4, %ymm2, %ymm5    # A*x
    vaddpd %ymm5, %ymm0, %ymm0
    vmulpd %ymm4, %ymm3, %ymm5    # B*x
    vaddpd %ymm5, %ymm1, %ymm1

    addq $4, %rsi
    decq %r10
    jnz .L_vector_loop

.L_scalar_start:
    # Reduce sumA
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    # Reduce sumB
    vextractf128 $1, %ymm1, %xmm3
    vaddpd %xmm3, %xmm1, %xmm1
    vpermilpd $1, %xmm1, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1

    # Remainder count = n % 4
    movq %r12, %rax
    andq $3, %rax
    movq %rax, %r11

.L_scalar_remainder:
    testq %r11, %r11
    jz .L_row_finish

    vmovsd (%r13,%rsi,8), %xmm2   # A[i][j]
    vmovsd (%r14,%rsi,8), %xmm3   # B[i][j]
    vmovsd (%rbx,%rsi,8), %xmm4   # x[j]

    vmulsd %xmm4, %xmm2, %xmm2    # A*x
    vaddsd %xmm2, %xmm0, %xmm0
    vmulsd %xmm4, %xmm3, %xmm3    # B*x
    vaddsd %xmm3, %xmm1, %xmm1

    incq %rsi
    decq %r11
    jmp .L_scalar_remainder

.L_row_finish:
    # y[i] = alpha * sumA + beta * sumB
    movsd %xmm8, %xmm2            # alpha
    vmulsd %xmm0, %xmm2, %xmm2    # alpha * sumA
    movsd %xmm9, %xmm3            # beta
    vmulsd %xmm1, %xmm3, %xmm3    # beta * sumB
    vaddsd %xmm2, %xmm3, %xmm0    # result

    vmovsd %xmm0, (%rbp,%rdi,8)   # store y[i]

    # Advance row pointers by n*8
    movq %r12, %rax
    shlq $3, %rax
    addq %rax, %r13
    addq %rax, %r14

    incq %rdi
    jmp .L_row_loop

.L_done:
    vzeroupper
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
