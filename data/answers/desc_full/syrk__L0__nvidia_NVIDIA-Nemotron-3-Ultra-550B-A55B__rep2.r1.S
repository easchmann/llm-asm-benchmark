.section .text
.globl syrk
.type syrk, @function
syrk:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments into callee-saved registers
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
    movq %rdx, %rbx          # C_base
    movq %rcx, %rbp          # A_base
    movq %rdi, %r12          # n
    movq %rsi, %r13          # m
    # Compute strides (n*8, m*8)
    leaq (,%r12,8), %r14     # n8 = n * 8
    leaq (,%r13,8), %r15     # m8 = m * 8

    # Save alpha and beta to xmm4, xmm5 (use vmovapd to avoid operand mismatch)
    vmovapd %xmm0, %xmm4      # alpha
    vmovapd %xmm1, %xmm5      # beta

    # Initialize outer loop
    xorq %rdi, %rdi          # i = 0
    movq %rbx, %rsi          # C_row_i = C_base
    movq %rbp, %rdx          # A_row_i = A_base

outer_loop:
    cmpq %r12, %rdi
    jge outer_end

    # Initialize j loop
    movq %rbp, %rcx          # A_row_j = A_base
    movq %rsi, %r8           # C_ij = C_row_i
    xorq %r9, %r9            # j = 0

j_loop:
    # Compute dot product of row i (in %rdx) and row j (in %rcx)
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator = 0

    # Vectorized part over k (4 doubles per iteration)
    movq %rdx, %rax          # tmp pointer for A_row_i
    movq %rcx, %r10          # tmp pointer for A_row_j
    movq %r13, %r11          # m
    shrq $2, %r11            # m_div4 = m / 4
    testq %r11, %r11
    jz scalar_remainder

vector_loop:
    vmovupd (%rax), %ymm1
    vmovupd (%r10), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %rax
    addq $32, %r10
    decq %r11
    jnz vector_loop

scalar_remainder:
    # Horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # Scalar remainder loop (0 to 3 elements)
    movq %r13, %r11
    andq $3, %r11            # remainder = m & 3
    testq %r11, %r11
    jz apply_alpha

scalar_loop:
    vmovsd (%rax), %xmm2
    vmovsd (%r10), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    addq $8, %rax
    addq $8, %r10
    decq %r11
    jnz scalar_loop

apply_alpha:
    vmulsd %xmm4, %xmm0, %xmm0   # multiply by alpha

    # Update C_ij: C_ij = beta * C_ij + alpha * dot
    vmovsd (%r8), %xmm1
    vmulsd %xmm5, %xmm1, %xmm1   # multiply by beta
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r8)

    # Next j
    incq %r9
    addq %r15, %rcx
    addq $8, %r8
    cmpq %rdi, %r9
    jle j_loop

    # Next i
    incq %rdi
    addq %r14, %rsi
    addq %r15, %rdx
    jmp outer_loop

outer_end:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size syrk, .-syrk
