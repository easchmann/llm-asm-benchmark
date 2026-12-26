    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Arguments (System V ABI):
    # %rdi = n
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rdx = A
    # %rcx = B
    # %r8 = tmp
    # %r9 = x
    # 8(%rsp) = y

    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %xmm6
    pushq %xmm7
    pushq %xmm8
    pushq %xmm9
    pushq %xmm10
    pushq %xmm11

    # Move y pointer from stack to %r11
    movq 48(%rsp), %r11

    # Save important values
    movq %rdi, %r12   # n
    movq %rdx, %r13   # A
    movq %rcx, %r14   # B
    movq %r8, %r15    # tmp
    movq %r9, %rbx    # x
    movupd %xmm0, %xmm8  # alpha
    movupd %xmm1, %xmm9  # beta

    # Outer loop: i from 0 to n-1
    xorl %edi, %edi         # i = 0

.Louter_loop:
    # Check if i >= n
    cmpq %r12, %rdi
    jge .Louter_loop_end

    # Initialize accumulators to zero
    vzeroall

    # Compute pointers for row i
    # A_ptr = A + i * n * 8
    movq %r12, %rsi
    imulq %rdi, %rsi        # rsi = i * n
    leaq (%r13, %rsi, 8), %rdx   # A_ptr = A + i*n*8

    # B_ptr = B + i * n * 8
    leaq (%r14, %rsi, 8), %rcx   # B_ptr = B + i*n*8

    # x_ptr = x
    movq %rbx, %r9

    # j_count = n
    movq %r12, %rsi

    # Vectorized inner loop: process 4 elements at a time
    # While rsi >= 4
    cmpq $3, %rsi
    jbe .Linner_remainder

.Linner_vec_loop:
    # Load 4 doubles from A, B, x
    vmovupd (%rdx), %ymm0    # vA
    vmovupd (%rcx), %ymm1    # vB
    vmovupd (%r9), %ymm2     # vx

    # Compute products and accumulate
    vmulpd %ymm2, %ymm0, %ymm0    # vA * vx
    vaddpd %ymm0, %ymm6, %ymm6    # acc_tmp_vec += vA*vx

    vmulpd %ymm2, %ymm1, %ymm1    # vB * vx
    vaddpd %ymm1, %ymm7, %ymm7    # acc_y_vec += vB*vx

    # Advance pointers
    addq $32, %rdx
    addq $32, %rcx
    addq $32, %r9
    subq $4, %rsi

    # Check if we can continue
    cmpq $3, %rsi
    ja .Linner_vec_loop

.Linner_remainder:
    # Handle remaining 0-3 elements
    # Initialize scalar accumulators
    vxorpd %xmm10, %xmm10, %xmm10  # tmp_scalar_rem = 0
    vxorpd %xmm11, %xmm11, %xmm11  # y_scalar_rem = 0

    testq %rsi, %rsi
    jz .Linner_done

.Linner_rem_loop:
    movsd (%rdx), %xmm3       # A[i][j]
    movsd (%rcx), %xmm4       # B[i][j]
    movsd (%r9), %xmm5        # x[j]

    # Multiply and accumulate
    vmulsd %xmm5, %xmm3, %xmm3   # A_val * x_val
    vaddsd %xmm3, %xmm10, %xmm10

    vmulsd %xmm5, %xmm4, %xmm4   # B_val * x_val
    vaddsd %xmm4, %xmm11, %xmm11

    addq $8, %rdx
    addq $8, %rcx
    addq $8, %r9
    decq %rsi
    testq %rsi, %rsi
    jnz .Linner_rem_loop

.Linner_done:
    # Horizontal sum ymm6 (4 partial sums -> 1 scalar)
    vextractf128 %xmm0, %ymm6, 1   # xmm0 = [e2, e3]
    vaddpd %xmm0, %ymm6, %ymm6     # ymm6[0]=e0+e2, ymm6[1]=e1+e3
    vhaddpd %ymm6, %ymm6, %ymm6    # ymm6[0]=total

    # Horizontal sum ymm7
    vextractf128 %xmm0, %ymm7, 1
    vaddpd %xmm0, %ymm7, %ymm7
    vhaddpd %ymm7, %ymm7, %ymm7

    # Add scalar remainders
    vaddsd %xmm10, %ymm6, %ymm6
    vaddsd %xmm11, %ymm7, %ymm7

    # Now ymm6[0] = dot_A, ymm7[0] = dot_B
    # Compute y[i] = alpha * dot_A + beta * dot_B
    vmulsd %xmm8, %ymm6, %xmm0    # alpha * dot_A
    vmulsd %xmm9, %ymm7, %xmm1    # beta * dot_B
    vaddsd %xmm1, %xmm0, %xmm0    # result

    # Store results
    vmovsd %ymm6, (%r15, %rdi, 8)  # tmp[i] = dot_A
    vmovsd %xmm0, (%r11, %rdi, 8)  # y[i] = alpha*dot_A + beta*dot_B

    # Next iteration
    incq %rdi
    jmp .Louter_loop

.Louter_loop_end:
    # Epilogue
    popq %xmm11
    popq %xmm10
    popq %xmm9
    popq %xmm8
    popq %xmm7
    popq %xmm6
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    vzeroupper
    ret

    .size gesummv, .-gesummv
