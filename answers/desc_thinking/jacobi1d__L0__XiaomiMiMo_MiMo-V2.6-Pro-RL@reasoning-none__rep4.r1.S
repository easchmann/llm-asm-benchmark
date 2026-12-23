    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # Args:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Save callee-saved registers
    pushq %r12
    pushq %r13
    
    movq %rdi, %r12 # tsteps
    
    # Setup constant 3.0
    # 3.0 = 0x4008000000000000
    movabsq $0x4008000000000000, %rax
    vmovq %xmm15, %rax
    vunpcklpd %xmm15, %xmm15, %xmm15
    
    # Check inputs
    testq %r12, %r12
    jle .Ldone
    cmpq $3, %rsi
    jl .Ldone
    
    # save pointers
    movq %rdx, %r10 # A (will modify offset)
    movq %rcx, %r11 # B (will modify offset)
    
    # Save n
    movq %rsi, %r13

.Ltime_loop:
    # Loop t from 1 to tsteps
    
    # --- Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ---
    
    # We process i from 1 to n-2.
    # Count = n-2.
    movq %r13, %rcx
    subq $2, %rcx
    
    # pointers
    # rdi = &A[i] (initially &A[1])
    # rax = &B[i] (initially &B[1])
    
    leaq 8(%r10), %rdi # &A[1]
    leaq 8(%r11), %rax # &B[1]
    
    # Vector loop: process 2 elements per iter
    
    cmpq $2, %rcx
    jl .Lp1_tail
    
.Lp1_vec:
    # Load A[i-1], A[i] (xmm0, mem[rdi-8])
    vmovupd -8(%rdi), %xmm0
    # Load A[i], A[i+1] (xmm1, mem[rdi])
    vmovupd 0(%rdi), %xmm1
    # Load A[i+1], A[i+2] (xmm2, mem[rdi+8])
    vmovupd 8(%rdi), %xmm2
    
    # Sum
    vaddpd %xmm1, %xmm0, %xmm0
    vaddpd %xmm2, %xmm0, %xmm0
    
    # Divide
    vdivpd %xmm15, %xmm0, %xmm0
    
    # Store
    vmovupd %xmm0, (%rax)
    
    addq $16, %rdi
    addq $16, %rax
    subq $2, %rcx
    cmpq $2, %rcx
    jge .Lp1_vec
    
.Lp1_tail:
    testq %rcx, %rcx
    jz .Lp1_end
    
.Lp1_scalar:
    vmovsd -8(%rdi), %xmm0 # A[i-1]
    vmovsd 0(%rdi), %xmm1  # A[i]
    vmovsd 8(%rdi), %xmm2  # A[i+1]
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vdivsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%rax)
    
    addq $8, %rdi
    addq $8, %rax
    decq %rcx
    jnz .Lp1_scalar

.Lp1_end:
    # --- Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ---
    
    # Count = n-2
    movq %r13, %rcx
    subq $2, %rcx
    
    # Reset pointers (Swap roles)
    # rdi = &B[i] (initially &B[1])
    # rax = &A[i] (initially &A[1])
    
    leaq 8(%r11), %rdi # &B[1]
    leaq 8(%r10), %rax # &A[1]
    
    cmpq $2, %rcx
    jl .Lp2_tail
    
.Lp2_vec:
    vmovupd -8(%rdi), %xmm0
    vmovupd 0(%rdi), %xmm1
    vmovupd 8(%rdi), %xmm2
    
    vaddpd %xmm1, %xmm0, %xmm0
    vaddpd %xmm2, %xmm0, %xmm0
    
    vdivpd %xmm15, %xmm0, %xmm0
    
    vmovupd %xmm0, (%rax)
    
    addq $16, %rdi
    addq $16, %rax
    subq $2, %rcx
    cmpq $2, %rcx
    jge .Lp2_vec
    
.Lp2_tail:
    testq %rcx, %rcx
    jz .Ltime_end
    
.Lp2_scalar:
    vmovsd -8(%rdi), %xmm0
    vmovsd 0(%rdi), %xmm1
    vmovsd 8(%rdi), %xmm2
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vdivsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%rax)
    
    addq $8, %rdi
    addq $8, %rax
    decq %rcx
    jnz .Lp2_scalar

.Ltime_end:
    decq %r12
    jnz .Ltime_loop

.Ldone:
    popq %r13
    popq %r12
    ret
