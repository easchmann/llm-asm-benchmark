    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    pushq %rbp
    movq %rsp, %rbp
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # tsteps in rdi, n in rsi, A in rdx, B in rcx
    movq %rdi, %r8    # tsteps
    movq %rsi, %r9    # n
    movq %rdx, %r10   # A
    movq %rcx, %r11   # B
    
    # Compute n-2 for inner loop bounds
    leaq -2(%r9), %r12   # r12 = n-2
    cmpq $0, %r8
    jle .Ldone
    
    # Main iteration loop
.Louter:
    # First pass: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # Process in chunks of 8 elements (AVX2)
    xorl %eax, %eax    # i = 0 (index start)
    
    # For elements 1 to n-2, but we'll do vectorized processing
    # Check if we have at least 8 elements to process
    cmpq $8, %r12
    jl .Lscalar_b_pass
    
    # Vectorized B pass
    xorl %eax, %eax
    # We need to start at index 1, so we use r13 = 1
    movq $1, %r13
    
    # Loop over chunks of 8
.Lvector_b_loop:
    # Check if we have 8 more elements
    movq %r12, %r14
    subq %r13, %r14
    cmpq $8, %r14
    jl .Lvector_b_done
    
    # Load A[i-1..i+6]
    leaq -8(%r10,%r13,8), %r15
    vmovupd (%r15), %ymm0    # A[i-1] to A[i+6]
    
    # Load A[i..i+7]
    leaq (%r10,%r13,8), %r15
    vmovupd (%r15), %ymm1    # A[i] to A[i+7]
    
    # Load A[i+1..i+8]
    leaq 8(%r10,%r13,8), %r15
    vmovupd (%r15), %ymm2    # A[i+1] to A[i+8]
    
    # Sum them up
    vaddpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    
    # Divide by 3
    vmulpd .Ldiv3(%rip), %ymm0, %ymm0
    
    # Store to B[i..i+7]
    leaq (%r11,%r13,8), %r15
    vmovupd %ymm0, (%r15)
    
    addq $8, %r13
    jmp .Lvector_b_loop
    
.Lvector_b_done:
    # Handle remaining elements
    movq %r13, %r13
    cmpq %r12, %r13
    jg .Lpass_a
    
.Lscalar_b_loop:
    cmpq %r12, %r13
    jg .Lpass_a
    
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movq %r13, %rax
    shlq $3, %rax    # offset = i * 8
    
    movsd (%r10,%rax), %xmm0    # A[i]
    movsd -8(%r10,%rax), %xmm1  # A[i-1]
    movsd 8(%r10,%rax), %xmm2   # A[i+1]
    
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd .Ldiv3scalar(%rip), %xmm0
    
    movsd %xmm0, (%r11,%rax)
    
    incq %r13
    jmp .Lscalar_b_loop
    
.Lpass_a:
    # Second pass: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    # Same structure as B pass but reversed arrays
    xorl %eax, %eax
    movq $1, %r13
    
    cmpq $8, %r12
    jl .Lscalar_a_pass
    
.Lvector_a_loop:
    movq %r12, %r14
    subq %r13, %r14
    cmpq $8, %r14
    jl .Lvector_a_done
    
    # Load B[i-1..i+6]
    leaq -8(%r11,%r13,8), %r15
    vmovupd (%r15), %ymm0
    
    # Load B[i..i+7]
    leaq (%r11,%r13,8), %r15
    vmovupd (%r15), %ymm1
    
    # Load B[i+1..i+8]
    leaq 8(%r11,%r13,8), %r15
    vmovupd (%r15), %ymm2
    
    vaddpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd .Ldiv3(%rip), %ymm0, %ymm0
    
    # Store to A[i..i+7]
    leaq (%r10,%r13,8), %r15
    vmovupd %ymm0, (%r15)
    
    addq $8, %r13
    jmp .Lvector_a_loop
    
.Lvector_a_done:
    movq %r13, %r13
    cmpq %r12, %r13
    jg .Lnext_tstep
    
.Lscalar_a_loop:
    cmpq %r12, %r13
    jg .Lnext_tstep
    
    movq %r13, %rax
    shlq $3, %rax
    
    movsd (%r11,%rax), %xmm0    # B[i]
    movsd -8(%r11,%rax), %xmm1  # B[i-1]
    movsd 8(%r11,%rax), %xmm2   # B[i+1]
    
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd .Ldiv3scalar(%rip), %xmm0
    
    movsd %xmm0, (%r10,%rax)
    
    incq %r13
    jmp .Lscalar_a_loop
    
.Lnext_tstep:
    decq %r8
    jnz .Louter
    
.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    
    .section .rodata
    .align 32
.Ldiv3:
    .double 0.3333333333333333
    .double 0.3333333333333333
    .double 0.3333333333333333
    .double 0.3333333333333333
    .double 0.3333333333333333
    .double 0.3333333333333333
    .double 0.3333333333333333
    .double 0.3333333333333333
.Ldiv3scalar:
    .double 3.0
    .size jacobi1d, .-jacobi1d
