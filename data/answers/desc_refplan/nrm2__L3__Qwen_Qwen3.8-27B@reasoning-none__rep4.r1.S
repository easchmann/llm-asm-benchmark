    .globl nrm2
    .type nrm2, @function
    .p2align 4
nrm2:
    # rdi = n, rsi = x
    # Preserve n in rcx for later use
    movq    %rdi, %rcx        # rcx = n
    movq    %rsi, %r8         # r8 = x pointer
    
    # Compute vector bound: n & ~3
    movq    %rcx, %rax
    andq    $-4, %rax         # rax = n & ~3
    
    # Initialize accumulator to zero
    vpxor   %ymm0, %ymm0
    
    # Vector loop: process 4 doubles at a time
    xorl    %ecx, %ecx        # i = 0 (use rcx as index, but we need n later)
    # Wait, I need n later. Let me use a different register.
    # Use r10 for loop index
    xorl    %r10d, %r10d     # r10 = 0
    
    cmpq    %rax, %r10
    jge     .Lscalar_start    # if n < 4, skip vector loop
    
.Lvector_loop:
    vmovupd (%r8,%r10,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    cmpq    %rax, %r10
    jl      .Lvector_loop
    
    # Horizontal reduction
    vextractf128 $1, %ymm0, %xmm1
    vaddpd    %xmm1, %ymm0, %ymm0
    vmovlpd   %ymm0, %xmm0
    vmovhpd   $4, %xmm0, %xmm1
    vaddpd    %xmm1, %xmm0, %xmm0
    # xmm0 now has sum of squares from vector part
    
    # Scalar tail starts at index rax
    movq    %rax, %r10        # r10 = start of scalar tail
    
.Lscalar_start:
    # If we didn't do vector work, r10 = 0 and xmm0 = 0
    cmpq    $0, %rax
    je      .Linit_xmm0_zero
    
    jmp     .Lscalar_loop_body
    
.Linit_xmm0_zero:
    vxorpd  %xmm0, %xmm0
    movq    $0, %r10
    # r10 = 0, start from beginning
    
.Lscalar_loop_body:
    cmpq    %rcx, %r10
    jge     .Ldone            # if r10 >= n, we're done
    
    # Load x[r10], square, add to xmm0
    vmovsd  (%r8,%r10,8), %xmm1
    vmulpd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %r10
    jmp     .Lscalar_loop_body
    
.Ldone:
    # Take square root
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
