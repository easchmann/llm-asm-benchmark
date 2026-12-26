# x86-64 assembly implementation of jacobi1d
# Uses AVX2 256-bit vectors for double-precision floating point operations
# System V AMD64 ABI: RDI=tsteps, RSI=n, RDX=A, RCX=B

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Function prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save parameters
    movq %rdi, %r15    # tsteps
    movq %rsi, %r14    # n
    movq %rdx, %r12    # A
    movq %rcx, %r13    # B

    # Precompute constants
    vbroadcastsd .LC1_div3(%rip), %ymm0    # 1.0/3.0 in all 4 lanes
    vmovapd %ymm0, %ymm15                   # Keep 1/3 in ymm15

    # Main time-stepping loop
    testq %r15, %r15
    jle .Lend_tsteps

.Ltsteps_loop:
    # ==========================================
    # First kernel: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # Vectorized with AVX2 (4 doubles per iteration)
    # ==========================================
    
    # Check if n >= 5 for vectorized path (need at least 1 vector: i=1,2,3,4)
    cmpq $5, %r14
    jl .Lscalar_B

    # Vectorized loop for B
    # i goes from 1 to n-4 in steps of 4
    # Last vector index: n-4 (covers n-4, n-3, n-2, n-1)
    # But we only write up to n-2, so last valid vector starts at n-5
    movq %r14, %rax
    subq $4, %rax          # n-4
    subq $1, %rax          # n-5 (last vector start index)
    # If n-5 < 1, no vector iterations
    cmpq $1, %rax
    jl .Lscalar_B

    movq $1, %rbx          # i = 1
    movq %rax, %r10        # save last vector start index
.Lvector_B_loop:
    # Load three overlapping vectors:
    # v0 = A[i-1..i+2]
    # v1 = A[i..i+3]
    # v2 = A[i+1..i+4]
    leaq -1(%rbx), %rax
    vmovupd (%r12,%rax,8), %ymm0
    vmovupd (%r12,%rbx,8), %ymm1
    leaq 1(%rbx), %rax
    vmovupd (%r12,%rax,8), %ymm2
    
    # Now ymm0 = A[i-1], A[i], A[i+1], A[i+2]
    # ymm1 = A[i], A[i+1], A[i+2], A[i+3]
    # ymm2 = A[i+1], A[i+2], A[i+3], A[i+4]
    # Perfect alignment for 4 computations
    
    vaddpd %ymm1, %ymm0, %ymm3    # ymm3 = A[i-1]+A[i], A[i]+A[i+1], A[i+1]+A[i+2], A[i+2]+A[i+3]
    vaddpd %ymm2, %ymm3, %ymm3    # ymm3 = sum of three
    vmulpd %ymm15, %ymm3, %ymm3   # multiply by 1/3
    vmovupd %ymm3, (%r13,%rbx,8)  # store to B[i..i+3]
    
    addq $4, %rbx
    cmpq %rbx, %r10       # r10 = n-5 (last vector start)
    jge .Lvector_B_loop

.Lscalar_B:
    # Scalar cleanup for B: i from rbx to n-2
    movq %r14, %rax
    subq $1, %rax         # n-1 (upper bound exclusive)
    cmpq %rbx, %rax
    jle .Ldone_B
    
.Lscalar_B_loop:
    vmovsd -8(%r12,%rbx,8), %xmm0    # A[i-1]
    vaddsd (%r12,%rbx,8), %xmm0, %xmm0  # + A[i]
    vaddsd 8(%r12,%rbx,8), %xmm0, %xmm0 # + A[i+1]
    vmulsd %xmm15, %xmm0, %xmm0       # * 1/3
    vmovsd %xmm0, (%r13,%rbx,8)       # B[i]
    incq %rbx
    cmpq %rbx, %rax
    jne .Lscalar_B_loop

.Ldone_B:
    # ==========================================
    # Second kernel: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    # ==========================================
    
    # Vectorized loop for A (same structure)
    cmpq $5, %r14
    jl .Lscalar_A
    
    movq %r14, %rax
    subq $4, %rax
    subq $1, %rax
    cmpq $1, %rax
    jl .Lscalar_A
    movq %rax, %r10
    movq $1, %rbx
    
.Lvector_A_loop:
    leaq -1(%rbx), %rax
    vmovupd (%r13,%rax,8), %ymm0      # B[i-1..i+2]
    vmovupd (%r13,%rbx,8), %ymm1      # B[i..i+3]
    leaq 1(%rbx), %rax
    vmovupd (%r13,%rax,8), %ymm2      # B[i+1..i+4]
    
    vaddpd %ymm1, %ymm0, %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmulpd %ymm15, %ymm3, %ymm3
    vmovupd %ymm3, (%r12,%rbx,8)      # Store to A[i..i+3]
    
    addq $4, %rbx
    cmpq %rbx, %r10
    jge .Lvector_A_loop

.Lscalar_A:
    movq %r14, %rax
    subq $1, %rax
    cmpq %rbx, %rax
    jle .Ldone_A
    
.Lscalar_A_loop:
    vmovsd -8(%r13,%rbx,8), %xmm0
    vaddsd (%r13,%rbx,8), %xmm0, %xmm0
    vaddsd 8(%r13,%rbx,8), %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r12,%rbx,8)
    incq %rbx
    cmpq %rbx, %rax
    jne .Lscalar_A_loop

.Ldone_A:
    decq %r15
    jne .Ltsteps_loop

.Lend_tsteps:
    # Function epilogue
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 16
.LC1_div3:
    .long 0x55555555  # 1.0/3.0 = 0.3333333333333333
    .long 0x3FD55555
    .long 0x55555555
    .long 0x3FD55555
    .long 0x55555555
    .long 0x3FD55555
    .long 0x55555555
    .long 0x3FD55555

.size jacobi1d, .-jacobi1d

