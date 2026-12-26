.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # System V AMD64 ABI register usage:
    # rdi = n (long)
    # rsi = alpha (double)
    # rdx = beta (double)
    # rcx = A (const double*)
    # r8  = B (const double*)
    # r9  = tmp (double*)
    # stack: x at 8(%rsp), y at 16(%rsp)

    # Prologue: save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments from registers and stack
    movq %rdi, %r12          # r12 = n
    movsd %xmm1, %xmm3       # xmm3 = alpha
    movsd %xmm2, %xmm4       # xmm4 = beta
    movq %rcx, %rdi          # rdi = A
    movq %r8, %rsi           # rsi = B
    movq %r9, %rdx           # rdx = tmp
    movq 56(%rsp), %r14      # r14 = x (8*6 saved regs + 8 return addr = 56)
    movq 64(%rsp), %r15      # r15 = y

    # Loop over rows i = 0 to n-1
    xorq %rax, %rax          # rax = i = 0

.row_loop:
    # Compute tmp[i] = sum_j A[i][j] * x[j]
    vxorpd %ymm0, %ymm0, %ymm0    # ymm0 = accumulator (4 doubles)
    xorq %rbx, %rbx               # rbx = j = 0

.inner_a_loop:
    cmpq %r12, %rbx
    jge .inner_a_done

    # Check if at least 4 elements remain
    leaq 4(%rbx), %r10
    cmpq %r12, %r10
    jg .inner_a_tail

    # Vectorized: 4 doubles
    vmovupd (%rdi, %rbx, 8), %ymm5        # A[i*n + j .. j+3]
    vmovupd (%r14, %rbx, 8), %ymm6        # x[j .. j+3]
    vfmadd231pd %ymm6, %ymm5, %ymm0       # ymm0 += ymm5 * ymm6
    addq $4, %rbx
    jmp .inner_a_loop

.inner_a_tail:
    # Scalar tail
    vmovsd (%rdi, %rbx, 8), %xmm5
    vmovsd (%r14, %rbx, 8), %xmm6
    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm5, %xmm0, %xmm0
    incq %rbx
    jmp .inner_a_loop

.inner_a_done:
    # Horizontal sum of ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm5         # high 128 bits
    vaddpd %xmm5, %xmm0, %xmm0            # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0           # horizontal add: xmm0[0]+=xmm0[1]
    vmovsd %xmm0, (%rdx, %rax, 8)         # tmp[i] = sum_Ax

    # Now compute y[i] = alpha * tmp[i] + beta * (B[i] * x)
    # Load tmp[i] (which is sum_Ax)
    vmovsd (%rdx, %rax, 8), %xmm5         # xmm5 = tmp[i]
    vmulsd %xmm3, %xmm5, %xmm5            # xmm5 = alpha * tmp[i]

    # Compute beta * (B[i] * x)
    vxorpd %ymm6, %ymm6, %ymm6            # ymm6 = sum_Bx (4 lanes)
    xorq %rbx, %rbx

.inner_b_loop:
    cmpq %r12, %rbx
    jge .inner_b_done

    leaq 4(%rbx), %r10
    cmpq %r12, %r10
    jg .inner_b_tail

    vmovupd (%rsi, %rbx, 8), %ymm7        # B[i*n + j .. j+3]
    vmovupd (%r14, %rbx, 8), %ymm8        # x[j .. j+3]
    vfmadd231pd %ymm8, %ymm7, %ymm6       # ymm6 += ymm7 * ymm8
    addq $4, %rbx
    jmp .inner_b_loop

.inner_b_tail:
    vmovsd (%rsi, %rbx, 8), %xmm7
    vmovsd (%r14, %rbx, 8), %xmm8
    vmulsd %xmm8, %xmm7, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6
    incq %rbx
    jmp .inner_b_loop

.inner_b_done:
    # Horizontal sum of ymm6
    vextractf128 $1, %ymm6, %xmm7
    vaddpd %xmm7, %xmm6, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6
    # Now xmm6[0] = sum_Bx
    vmulsd %xmm4, %xmm6, %xmm6            # beta * sum_Bx
    vaddsd %xmm6, %xmm5, %xmm5            # alpha*tmp[i] + beta*sum_Bx
    vmovsd %xmm5, (%r15, %rax, 8)         # y[i] = result

    # Next row
    incq %rax
    addq %r12, %rdi       # A += n*8 (next row)
    addq %r12, %rsi       # B += n*8
    cmpq %r12, %rax
    jl .row_loop

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gesummv, .-gesummv
