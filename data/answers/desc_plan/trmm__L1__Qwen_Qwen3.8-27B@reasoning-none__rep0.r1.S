	.text
	.globl trmm
	.type trmm, @function

trmm:
    # Arguments (System V AMD64):
    # %rdi = m
    # %rsi = n
    # %xmm0 = alpha
    # %rdx = A (const double*)
    # %rcx = B (double*)
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Setup
    movq %rdi, %r15    # r15 = m
    movq %rsi, %r14    # r14 = n
    movq %rdx, %rbx    # rbx = A base
    movq %rcx, %r12    # r12 = B base
    
    # Save alpha to stack (5 pushes = 40 bytes)
    # Current rsp: [rsp+0]=r15, [rsp+8]=r14, [rsp+16]=r13, [rsp+24]=r12, [rsp+32]=rbx
    # Store alpha at [rsp+40]
    movsd %xmm0, 40(%rsp)
    
    # If m == 0, just return
    cmpq $0, %r15
    je .Ldone
    
    # i = 0
    xorq %rax, %rax    # rax = i
    
.Louter_loop:
    # i is in rax, rax < r15 (m)
    
    # Compute address of B[i, 0] = r12 + i * n * 8
    movq %r14, %r13
    imulq %rax, %r13   # r13 = i * n
    salq $3, %r13      # r13 = i * n * 8
    addq %r12, %r13    # r13 = &B[i, 0]
    
    # Scale B[i, 0..n-1] by alpha
    movsd 40(%rsp), %xmm0   # load alpha
    
    # Vectorized scale: 4 doubles at a time
    movq %r14, %rcx
    shrq $2, %rcx           # rcx = n / 4
    movq %r13, %r11         # r11 = pointer to B[i, j]
    
.Lscale_vec_loop:
    testq %rcx, %rcx
    je .Lscale_vec_done
    decq %rcx
    vmovupd (%r11), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11)
    addq $32, %r11
    jmp .Lscale_vec_loop

.Lscale_vec_done:
    # Handle remainder: n % 4 elements
    movq %r14, %rcx
    andq $3, %rcx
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
    
    # k loop: k = i+1 to m-1
    leaq 1(%rax), %rcx   # rcx = k = i+1
    
.Lk_loop:
    cmpq %r15, %rcx
    je .Lk_loop_done
    
    # k is in rcx
    # Load A[k][i]: address = rbx + (k*m + i) * 8
    movq %rcx, %r10
    imulq %r15, %r10     # r10 = k * m
    addq %rax, %r10      # r10 = k*m + i
    salq $3, %r10        # r10 = (k*m + i) * 8
    addq %rbx, %r10      # r10 = &A[k][i]
    
    # Load A[k][i] and multiply by alpha
    movsd (%r10), %xmm1
    movsd 40(%rsp), %xmm0
    mulsd %xmm0, %xmm1   # xmm1 = alpha * A[k][i]
    
    # Broadcast to ymm
    vbroadcastsd %xmm1, %ymm1
    
    # Compute address of B[k, 0] = r12 + k * n * 8
    movq %rcx, %r10
    imulq %r14, %r10     # r10 = k * n
    salq $3, %r10        # r10 = k * n * 8
    addq %r12, %r10      # r10 = &B[k, 0]
    
    # Now iterate over j: B[i,j] += (alpha*A[k][i]) * B[k,j]
    # r13 = &B[i,0] (saved earlier, still valid)
    # r10 = &B[k,0]
    
    movq %r13, %r8       # r8 = pointer to B[i, j]
    movq %r10, %r9       # r9 = pointer to B[k, j]
    movq %r14, %r11      # r11 = n (total elements)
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

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

	.size trmm, .-trmm
