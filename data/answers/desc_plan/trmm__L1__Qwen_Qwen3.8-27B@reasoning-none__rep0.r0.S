	.text
	.globl trmm
	.type trmm, @function

trmm:
    # Arguments:
    # %rdi = m
    # %rsi = n  
    # %xmm0 = alpha
    # %rdx = A
    # %rcx = B
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Setup registers
    movq %rdi, %r15    # r15 = m
    movq %rsi, %r14    # r14 = n
    movq %rdx, %rbx    # rbx = A base
    movq %rcx, %r12    # r12 = B base
    
    # Save alpha to stack (5 pushes = 40 bytes offset from original rsp)
    # Current rsp is 40 bytes below original
    # Stack frame: [rsp+0] = r15, [rsp+8] = r14, [rsp+16] = r13, [rsp+24] = r12, [rsp+32] = rbx
    # Let's store alpha at [rsp+40] which is the original rsp location
    movsd %xmm0, 40(%rsp)
    
    # Check m
    cmpq $0, %r15
    je .Ldone
    
    # i = 0
    xorq %rax, %rax    # rax = i
    
.Louter_loop:
    # i is in rax
    # Check if i == m-1
    cmpq %rax, %r15
    je .Lonly_scale
    
    # Process row i: B[i,:] = alpha * (B[i,:] + sum_{k=i+1}^{m-1} A[k][i] * B[k,:])
    
    # Compute address of B[i, 0]
    # addr = r12 + i * n * 8
    movq %r14, %r13
    imulq %rax, %r13   # r13 = i * n
    salq $3, %r13      # r13 = i * n * 8
    addq %r12, %r13    # r13 = &B[i, 0]
    
    # Scale B[i, 0..n-1] by alpha
    # Load alpha
    movsd 40(%rsp), %xmm0
    
    # Vectorized scale: process 4 doubles at a time
    # n is in r14
    movq %r14, %rcx    # rcx = remaining count
    shrq $2, %rcx      # rcx = n / 4 (number of 4-double chunks)
    
    leaq 0(%r13), %r14  # r14 = pointer to B[i, j], j starts at 0
    # But we need n for later. Let's use different registers.
    # Let me use: r13 = &B[i,0], and we'll iterate with a counter
    
    # Actually, let me restructure. Use %r14 for the data pointer, %rcx for iteration count.
    # Save n temporarily since we clobbered r14 above.
    # Wait, I used r13 for address computation, so r14 is still n.
    # Let me use %r11 for the data pointer in the j-loop.
    
    movq %r13, %r11    # r11 = current pointer in row i of B
    movq %r14, %rcx    # rcx = n (total elements)
    shrq $2, %rcx      # rcx = n/4 (chunks of 4)
    movsd 40(%rsp), %xmm0
    
.Lscale_vec_loop:
    testq %rcx, %rcx
    je .Lscale_done
    decq %rcx
    vmovupd (%r11), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11)
    addq $32, %r11
    jmp .Lscale_vec_loop

.Lscale_done:
    # Handle remainder: n % 4 elements
    movq %r14, %rcx
    andq $3, %rcx
    # rcx = n % 4
.Lscale_rem_loop:
    testq %rcx, %rcx
    je .Lscale_rem_done
    decq %rcx
    movsd (%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r11)
    addq $8, %r11
    jmp .Lscale_rem_loop
.Lscale_rem_done:

    # Now B[i, :] has been scaled by alpha.
    # Add contributions: for k = i+1 to m-1:
    #   B[i, :] += alpha * A[k][i] * B[k, :]
    
    # k starts at i+1
    leaq 1(%rax), %rcx   # rcx = k = i+1
    
.Lk_loop:
    cmpq %r15, %rcx
    je .Lk_loop_done
    
    # k is in rcx
    # Load A[k][i]: address = rbx + k * m * 8 + i * 8
    # = rbx + (k*m + i) * 8
    movq %rcx, %r11
    imulq %r15, %r11     # r11 = k * m
    addq %rax, %r11      # r11 = k*m + i
    salq $3, %r11        # r11 = (k*m + i) * 8
    addq %rbx, %r11      # r11 = &A[k][i]
    
    # Load A[k][i] and multiply by alpha
    movsd (%r11), %xmm1
    movsd 40(%rsp), %xmm0
    mulsd %xmm0, %xmm1   # xmm1 = alpha * A[k][i]
    
    # Broadcast to ymm
    vbroadcastsd %xmm1, %ymm1
    
    # B[k, 0] address = r12 + k * n * 8
    movq %rcx, %r10
    imulq %r14, %r10     # r10 = k * n
    salq $3, %r10        # r10 = k * n * 8
    addq %r12, %r10      # r10 = &B[k, 0]
    
    # B[i, 0] is still at r13 (we haven't modified it since the scale)
    # Wait, r13 was set to &B[i,0] earlier. Let me verify it's still valid.
    # Yes, r13 = &B[i,0] from before.
    
    # Now iterate over j: B[i,j] += (alpha*A[k][i]) * B[k,j]
    movq %r14, %r11      # r11 = n (total elements for this j-loop)
    movq %r13, %r8       # r8 = pointer to B[i, j]
    movq %r10, %r9       # r9 = pointer to B[k, j]
    
    # Vectorized: 4 doubles at a time
    shrq $2, %r11        # r11 = n/4 chunks
.Linner_vec_loop:
    testq %r11, %r11
    je .Linner_vec_done
    decq %r11
    vmovupd (%r9), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%r8), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r8)
    addq $32, %r8
    addq $32, %r9
    jmp .Linner_vec_loop

.Linner_vec_done:
    # Handle remainder
    movq %r14, %r11
    andq $3, %r11
.Linner_rem_loop:
    testq %r11, %r11
    je .Linner_rem_done
    decq %r11
    movsd (%r9), %xmm2
    mulsd %xmm1, %xmm2
    movsd (%r8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r8)
    addq $8, %r8
    addq $8, %r9
    jmp .Linner_rem_loop
.Linner_rem_done:

    # Next k
    incq %rcx
    jmp .Lk_loop

.Lk_loop_done:
    # Next i
    incq %rax
    cmpq %r15, %rax
    jl .Louter_loop
    jmp .Ldone

.Lonly_scale:
    # i == m-1: just scale B[i,:] by alpha (already done in the general case when k loop is empty)
    # But we entered here without scaling. Let's scale now.
    # Actually, looking at the logic: if i == m-1, the k loop would be empty, so we just need to scale.
    # But in the code above, we scale first, then do the k loop. If i==m-1, we skip to here.
    # So we need to scale B[i,:] by alpha.
    
    # Compute address of B[i, 0]
    movq %r14, %r13
    imulq %rax, %r13
    salq $3, %r13
    addq %r12, %r13    # r13 = &B[i, 0]
    
    movq %r13, %r11    # r11 = pointer
    movq %r14, %rcx
    shrq $2, %rcx
    movsd 40(%rsp), %xmm0
    
.Lonly_scale_vec:
    testq %rcx, %rcx
    je .Lonly_scale_vec_done
    decq %rcx
    vmovupd (%r11), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11)
    addq $32, %r11
    jmp .Lonly_scale_vec

.Lonly_scale_vec_done:
    movq %r14, %rcx
    andq $3, %rcx
.Lonly_scale_rem:
    testq %rcx, %rcx
    je .Lonly_scale_rem_done
    decq %rcx
    movsd (%r11), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r11)
    addq $8, %r11
    jmp .Lonly_scale_rem
.Lonly_scale_rem_done:

    incq %rax
    cmpq %r15, %rax
    jl .Louter_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

	.size trmm, .-trmm
