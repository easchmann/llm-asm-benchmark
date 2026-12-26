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
.Lvector_B_loop:
    # Load A[i-1], A[i], A[i+1] for 4 consecutive i values
    # i in rbx, so we need A[rbx-1 .. rbx+4]
    
    # v0 = A[i-1 .. i+2] (4 elements starting at i-1)
    vmovupd (%r12,%rbx,8), %ymm0          # A[i] .. A[i+3]  -- WRONG, need i-1
    # Correct: base at A + (i-1)*8
    leaq -1(%rbx), %rax
    vmovupd (%r12,%rax,8), %ymm0          # A[i-1], A[i], A[i+1], A[i+2]
    vmovupd 32(%r12,%rax,8), %ymm1        # A[i+3], A[i+4], A[i+5], A[i+6]
    
    # Now we have:
    # ymm0 = A[i-1], A[i], A[i+1], A[i+2]
    # ymm1 = A[i+3], A[i+4], A[i+5], A[i+6]
    
    # We need for each of 4 lanes j=0..3:
    # B[i+j] = (A[i+j-1] + A[i+j] + A[i+j+1]) / 3
    # 
    # For j=0: A[i-1], A[i], A[i+1]  -> ymm0[0], ymm0[1], ymm0[2]
    # For j=1: A[i], A[i+1], A[i+2]  -> ymm0[1], ymm0[2], ymm0[3]
    # For j=2: A[i+1], A[i+2], A[i+3] -> ymm0[2], ymm0[3], ymm1[0]
    # For j=3: A[i+2], A[i+3], A[i+4] -> ymm0[3], ymm1[0], ymm1[1]
    
    # Shuffle to get three vectors:
    # v_left  = A[i-1], A[i], A[i+1], A[i+2]
    # v_mid   = A[i], A[i+1], A[i+2], A[i+3]
    # v_right = A[i+1], A[i+2], A[i+3], A[i+4]
    
    vmovapd %ymm0, %ymm2      # v_left = ymm0
    
    # v_mid: shift ymm0 left by 1 element (64 bits), bring in ymm1[0]
    vperm2f128 $0x21, %ymm0, %ymm1, %ymm3  # ymm3 = [ymm0[2], ymm0[3], ymm1[0], ymm1[1]]
    vblendpd $0b1110, %ymm0, %ymm3, %ymm4  # Not quite right
    
    # Better approach: use vpermpd and vperm2f128
    # v_mid = A[i], A[i+1], A[i+2], A[i+3]
    vextractf128 $1, %ymm0, %xmm5        # xmm5 = A[i+2], A[i+3]
    vextractf128 $0, %ymm1, %xmm6        # xmm6 = A[i+3], A[i+4]
    vinsertf128 $1, %xmm6, %ymm0, %ymm4  # ymm4 = A[i], A[i+1], A[i+3], A[i+4] -- wrong
    
    # Let's use a simpler approach: compute with 3 loads and shuffles
    # Actually, we can use the fact that we can do 3 separate adds
    
    # Method: Load three overlapping vectors
    # v0 = A[i-1..i+2]
    # v1 = A[i..i+3]
    # v2 = A[i+1..i+4]
    
    # We already have v0 in ymm0
    # v1 = A[i..i+3] = ymm0[1..3] + ymm1[0]
    vperm2f128 $0x20, %ymm0, %ymm1, %ymm3  # ymm3 = [ymm0[2], ymm0[3], ymm1[0], ymm1[1]] -- no
    
    # vperm2f128 $imm8, src1, src2, dest
    # imm8[1:0] selects src1 128-bit lane for dest[127:0]
    # imm8[3:2] selects src2 128-bit lane for dest[255:128]
    # imm8[4] = 1 means src1 for high, imm8[5] = 1 means src2 for low? No.
    # Actually: dest[127:0] = src1[128*imm8[0]+127:128*imm8[0]]
    # dest[255:128] = src2[128*imm8[2]+127:128*imm8[2]]
    # with bit 4 and 5 for high/low? No, standard encoding:
    # vperm2f128 ymm1, ymm2, ymm3, imm8
    # dst[127:0] = (imm8[0] ? ymm2 : ymm1)[128*imm8[1]+127:128*imm8[1]]
    # dst[255:128] = (imm8[4] ? ymm2 : ymm1)[128*imm8[5]+127:128*imm8[5]]
    # Simpler: use vpermpd within lanes and vperm2f128 across lanes
    
    # Let's use vmovupd for three overlapping loads - simpler and fast enough
    # Load A[i-1 .. i+2] -> ymm0
    # Load A[i .. i+3] -> ymm1
    # Load A[i+1 .. i+4] -> ymm2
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
