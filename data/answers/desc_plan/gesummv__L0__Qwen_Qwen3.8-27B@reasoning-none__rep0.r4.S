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
    # Save y pointer (it's on the stack at 8(%rsp) originally, but after 5 pushes it's at 8+40=48(%rsp))
    # Wait, let's calculate stack offset.
    # Original stack: [y at 8(%rsp)]
    # After push %rbx: rsp-8
    # After push %r12: rsp-16
    # After push %r13: rsp-24
    # After push %r14: rsp-32
    # After push %r15: rsp-40
    # So y is at 8 + 40 = 48(%rsp)
    movq 48(%rsp), %r11    # Save y pointer in %r11

    # We need space to save SSE callee-saved registers %xmm6-%xmm15
    # That's 10 registers * 16 bytes = 160 bytes.
    # Also, let's keep 16-byte alignment. Current rsp is not necessarily 16-byte aligned.
    # Let's subtract a chunk of memory.
    subq $160, %rsp
    
    # Save SSE callee-saved registers
    movupd %xmm6, 0(%rsp)
    movupd %xmm7, 16(%rsp)
    movupd %xmm8, 32(%rsp)
    movupd %xmm9, 48(%rsp)
    movupd %xmm10, 64(%rsp)
    movupd %xmm11, 80(%rsp)
    movupd %xmm12, 96(%rsp)
    movupd %xmm13, 112(%rsp)
    movupd %xmm14, 128(%rsp)
    movupd %xmm15, 144(%rsp)

    # Save important values to callee-saved GPRs
    movq %rdi, %r12   # n
    movq %rdx, %r13   # A
    movq %rcx, %r14   # B
    movq %r8, %r15    # tmp
    movq %r9, %rbx    # x

    # Save alpha and beta to SSE callee-saved registers (since %xmm0/1 might be clobbered)
    movupd %xmm0, %xmm8   # alpha
    movupd %xmm1, %xmm9   # beta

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
    # We need to sum 4 doubles in %ymm6.
    # Method: Extract upper 128 bits, add to lower, then sum the two doubles in the result.
    
    # Get upper 128 bits into xmm0
    vextractf128 $1, %ymm6, %xmm0
    # Add upper to lower (both are 2 doubles)
    vaddpd %xmm0, %xmm6, %xmm6
    # Now %xmm6 (lower 128 bits) contains [e0+e2, e1+e3]
    
    # Sum the two doubles in %xmm6
    # We can use vhaddpd or shufpd + addsd
    # Let's use vhaddpd %xmm6, %xmm6, %xmm6? 
    # vhaddpd adds pairs: [a+b, c+d, ...]
    # If we do vhaddpd %xmm6, %xmm6, %xmm6, it computes [ (e0+e2)+(e1+e3), ... ]
    # This is exactly what we want for the lower double.
    vhaddpd %xmm6, %xmm6, %xmm6
    # The result is in the lower double of %xmm6.
    vmovsd %xmm6, %xmm2     # dot_A

    # Same for ymm7
    vextractf128 $1, %ymm7, %xmm0
    vaddpd %xmm0, %xmm7, %xmm7
    vhaddpd %xmm7, %xmm7, %xmm7
    vmovsd %xmm7, %xmm4     # dot_B

    # Add scalar remainders
    vaddsd %xmm10, %xmm2, %xmm2  # dot_A += rem_A
    vaddsd %xmm11, %xmm4, %xmm4  # dot_B += rem_B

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
    # Restore SSE callee-saved registers
    movupd 0(%rsp), %xmm6
    movupd 16(%rsp), %xmm7
    movupd 32(%rsp), %xmm8
    movupd 48(%rsp), %xmm9
    movupd 64(%rsp), %xmm10
    movupd 80(%rsp), %xmm11
    movupd 96(%rsp), %xmm12
    movupd 112(%rsp), %xmm13
    movupd 128(%rsp), %xmm14
    movupd 144(%rsp), %xmm15
    
    addq $160, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size gesummv, .-gesummv
