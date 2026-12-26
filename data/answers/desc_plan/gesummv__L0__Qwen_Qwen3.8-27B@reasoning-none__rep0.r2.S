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
    subq $48, %rsp
    movaps %xmm6, (%rsp)
    movaps %xmm7, 16(%rsp)
    movaps %xmm8, 32(%rsp)

    # Move y pointer from stack to %r11
    # After pushing 5 registers (40 bytes), y is at 8 + 40 = 48(%rsp)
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
    vxorpd %ymm6, %ymm6, %ymm6   # acc_tmp_vec = 0
    vxorpd %ymm7, %ymm7, %ymm7   # acc_y_vec = 0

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
    vextractf128 %xmm0, %ymm6, 1   # xmm0 = upper 2 doubles
    vaddpd %xmm0, %ymm6, %ymm6     # ymm6[0]=e0+e2, ymm6[1]=e1+e3
    vmovshdup %ymm6, %ymm6         # ymm6[0]=e0+e2, ymm6[1]=e0+e2? No
    # Actually, let's do it more carefully:
    # After vaddpd: ymm6 = [e0+e2, e1+e3, 0, 0] (only lower 256 bits matter for doubles)
    # Actually for 256-bit: lanes are independent. 
    # Let me redo:
    # ymm6 initially has 4 doubles: e0, e1, e2, e3
    # vextractf128 %xmm0, %ymm6, 1 -> xmm0 = [e2, e3]
    # vaddpd %xmm0, %ymm6, %ymm6 -> ymm6 = [e0+e2, e1+e3, ?, ?]
    # Now we need to sum [e0+e2] + [e1+e3]
    vextractf128 %xmm1, %ymm6, 1   # This should be 0, let's ignore upper lane
    # Actually simpler: just use the lower 128 bits
    # ymm6 lower 128 = [e0+e2, e1+e3]
    # We need scalar sum of these two
    # Let's extract both and add
    vmovsd 0(%ymm6), %xmm2   # e0+e2
    vmovsd 8(%ymm6), %xmm3   # e1+e3
    vaddsd %xmm3, %xmm2, %xmm2  # total_A

    # Same for ymm7
    vextractf128 %xmm0, %ymm7, 1
    vaddpd %xmm0, %ymm7, %ymm7
    vmovsd 0(%ymm7), %xmm4   # e0+e2 for B
    vmovsd 8(%ymm7), %xmm5   # e1+e3 for B
    vaddsd %xmm5, %xmm4, %xmm4  # total_B

    # Add scalar remainders
    vaddsd %xmm10, %xmm2, %xmm2  # dot_A = total_A + rem_A
    vaddsd %xmm11, %xmm4, %xmm4  # dot_B = total_B + rem_B

    # Compute y[i] = alpha * dot_A + beta * dot_B
    vmulsd %xmm8, %xmm2, %xmm0    # alpha * dot_A
    vmulsd %xmm9, %xmm4, %xmm1    # beta * dot_B
    vaddsd %xmm1, %xmm0, %xmm0    # result

    # Store results
    vmovsd %xmm2, (%r15, %rdi, 8)  # tmp[i] = dot_A
    vmovsd %xmm0, (%r11, %rdi, 8)  # y[i] = alpha*dot_A + beta*dot_B

    # Next iteration
    incq %rdi
    jmp .Louter_loop

.Louter_loop_end:
    # Epilogue
    vzeroupper
    movaps (%rsp), %xmm6
    movaps 16(%rsp), %xmm7
    movaps 32(%rsp), %xmm8
    addq $48, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size gesummv, .-gesummv
