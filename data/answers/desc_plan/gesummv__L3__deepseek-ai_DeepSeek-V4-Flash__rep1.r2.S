.globl gesummv
.text

gesummv:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    
    # Move n and pointers to save registers
    movq %rdi, %r15        # r15 = n
    movq %rsi, %r10        # r10 = A base
    movq %rdx, %r11        # r11 = B base
    movq %rcx, %r12        # r12 = tmp base
    movq %r8, %r13         # r13 = x base
    movq %r9, %r14         # r14 = y base
    
    # Initialize outer loop counter
    xorl %ebx, %ebx        # rbx = i = 0
    
    # Copy alpha and beta to registers for later use
    vmovapd %xmm0, %xmm15  # xmm15 = alpha
    vmovapd %xmm1, %xmm14  # xmm14 = beta
    
.outer_loop:
    cmpq %r15, %rbx        # i < n?
    jge .done
    
    # Compute i*n for row offset
    movq %rbx, %rax
    imulq %r15, %rax       # rax = i * n
    
    # Compute A_row = A + (i*n)*8
    leaq (%r10,%rax,8), %rsi  # rsi = &A[i][0]
    # Compute B_row = B + (i*n)*8
    leaq (%r11,%rax,8), %rdx  # rdx = &B[i][0]
    
    # Initialize accumulators
    vxorpd %ymm2, %ymm2, %ymm2  # ymm2 = 0 (A·x accumulator)
    vxorpd %ymm3, %ymm3, %ymm3  # ymm3 = 0 (B·x accumulator)
    vxorpd %xmm13, %xmm13, %xmm13 # xmm13 = 0 (beta scalar accumulator)
    
    # Initialize tmp[i] = 0.0
    vxorpd %xmm7, %xmm7, %xmm7
    movsd %xmm7, (%r12,%rbx,8)   # tmp[i] = 0
    
    # Initialize inner loop counter
    xorl %ecx, %ecx        # rcx = j = 0
    
    # Check if vector loop is possible: n >= 4
    cmpq $4, %r15
    jl .scalar_loop_start
    
.vector_loop:
    # Check j+3 < n
    leaq 3(%rcx), %rax
    cmpq %r15, %rax
    jge .vector_loop_end
    
    # Load 4 elements from A row
    vmovupd (%rsi,%rcx,8), %ymm4
    # Load 4 elements from B row
    vmovupd (%rdx,%rcx,8), %ymm5
    # Load 4 elements from x
    vmovupd (%r13,%rcx,8), %ymm6
    
    # A·x part
    vmulpd %ymm4, %ymm6, %ymm7
    vaddpd %ymm7, %ymm2, %ymm2
    
    # B·x part
    vmulpd %ymm5, %ymm6, %ymm7
    vaddpd %ymm7, %ymm3, %ymm3
    
    addq $4, %rcx          # j += 4
    jmp .vector_loop
    
.vector_loop_end:
    # Horizontal reduction of ymm2 (A·x accumulator)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddpd %xmm5, %xmm4, %xmm4
    # xmm4 now contains sum of A·x for this row
    movsd %xmm4, (%r12,%rbx,8)    # tmp[i] = sum
    
    # Horizontal reduction of ymm3 (B·x accumulator)
    vextractf128 $1, %ymm3, %xmm5
    vaddpd %xmm5, %xmm3, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm6
    vaddpd %xmm6, %xmm5, %xmm5
    # xmm5 now contains sum of B·x for this row
    vmovapd %xmm5, %xmm13   # Save beta accumulator
    
    # Handle scalar remainder after vector loop
    jmp .scalar_loop_start
    
.scalar_loop_start:
    # Handle scalar remainder (rcx is current index)
    cmpq %r15, %rcx
    jge .combine
    
.scalar_loop:
    # Load single elements
    movsd (%rsi,%rcx,8), %xmm4    # a = A[i][j]
    movsd (%rdx,%rcx,8), %xmm5    # b = B[i][j]
    movsd (%r13,%rcx,8), %xmm6    # xv = x[j]
    
    # tmp[i] += a * xv
    vmulsd %xmm4, %xmm6, %xmm7
    movsd (%r12,%rbx,8), %xmm8
    vaddsd %xmm7, %xmm8, %xmm8
    movsd %xmm8, (%r12,%rbx,8)
    
    # acc_beta += b * xv
    vmulsd %xmm5, %xmm6, %xmm7
    vaddsd %xmm7, %xmm13, %xmm13
    
    incq %rcx
    cmpq %r15, %rcx
    jl .scalar_loop
    
.combine:
    # Compute y[i] = alpha * tmp[i] + beta * acc_beta
    vmovsd (%r12,%rbx,8), %xmm0   # load tmp[i]
    vmulsd %xmm15, %xmm0, %xmm0   # alpha * tmp[i]
    vmulsd %xmm14, %xmm13, %xmm1  # beta * acc_beta
    vaddsd %xmm0, %xmm1, %xmm0
    movsd %xmm0, (%r14,%rbx,8)    # y[i] = result
    
    incq %rbx
    jmp .outer_loop
    
.done:
    vzeroupper
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
