.section .rodata
.align 8
one_third:
    .double 0.333333333333333314829616256247390992939472198486328125  # 1.0/3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    # Prologue: save callee-saved registers (6 registers = 48 bytes, 16-byte aligned)
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Copy arguments to callee-saved registers
    movq %rdi, %rbx        # tsteps
    movq %rsi, %r12        # n
    movq %rdx, %r13        # A
    movq %rcx, %r14        # B
    
    # Load constant 1/3 into YMM3 (broadcast to all 4 lanes)
    vbroadcastsd one_third(%rip), %ymm3
    
    # Outer loop over tsteps
.Louter:
    # ===== First inner pass: src = A (%r13), dst = B (%r14) =====
    
    # Vector loop limit: n - 5 (process i = 1 .. n-5 step 4)
    movq %r12, %r10       # n
    subq $5, %r10         # n - 5
    
    # Initialize loop index i = 1
    movq $1, %r15
    
    # Vector loop: process 4 elements per iteration (AVX2, 256-bit = 4 doubles)
    cmpq %r10, %r15
    jg .Lpass1_scalar     # if n < 5, skip vector loop
    
.Lpass1_vector:
    # Load three overlapping vectors with correct offsets:
    #   YMM0 = src[i-1 .. i+2]  (address: src + (i-1)*8 = src + i*8 - 8)
    #   YMM1 = src[i   .. i+3]  (address: src + i*8)
    #   YMM2 = src[i+1 .. i+4]  (address: src + (i+1)*8 = src + i*8 + 8)
    vmovupd -8(%r13,%r15,8), %ymm0
    vmovupd (%r13,%r15,8), %ymm1
    vmovupd 8(%r13,%r15,8), %ymm2
    
    # Compute (YMM0 + YMM1 + YMM2) * (1/3)
    vaddpd %ymm1, %ymm0, %ymm4
    vaddpd %ymm2, %ymm4, %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    
    # Store 4 results to dst[i .. i+3]
    vmovupd %ymm4, (%r14,%r15,8)
    
    # Increment i by 4
    addq $4, %r15
    cmpq %r10, %r15
    jle .Lpass1_vector
    
.Lpass1_scalar:
    # Scalar remainder loop: i from %r15 to n-2 inclusive
    # Upper bound: i < n-1  →  i ≤ n-2
    movq %r12, %r11
    subq $1, %r11         # n-1 (exclusive)
    
    cmpq %r11, %r15
    jge .Lpass1_done
    
.Lpass1_scalar_loop:
    # Load three scalars: src[i-1], src[i], src[i+1]
    vmovsd -8(%r13,%r15,8), %xmm0
    vmovsd (%r13,%r15,8), %xmm1
    vmovsd 8(%r13,%r15,8), %xmm2
    
    # Compute (xmm0 + xmm1 + xmm2) / 3
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmulsd %xmm3, %xmm0, %xmm0
    
    # Store to dst[i]
    vmovsd %xmm0, (%r14,%r15,8)
    
    incq %r15
    cmpq %r11, %r15
    jl .Lpass1_scalar_loop
    
.Lpass1_done:
    
    # ===== Second inner pass: src = B (%r14), dst = A (%r13) =====
    
    # Vector loop limit: n - 5
    movq %r12, %r10
    subq $5, %r10
    
    movq $1, %r15
    
    cmpq %r10, %r15
    jg .Lpass2_scalar
    
.Lpass2_vector:
    vmovupd -8(%r14,%r15,8), %ymm0
    vmovupd (%r14,%r15,8), %ymm1
    vmovupd 8(%r14,%r15,8), %ymm2
    
    vaddpd %ymm1, %ymm0, %ymm4
    vaddpd %ymm2, %ymm4, %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    
    vmovupd %ymm4, (%r13,%r15,8)
    
    addq $4, %r15
    cmpq %r10, %r15
    jle .Lpass2_vector
    
.Lpass2_scalar:
    movq %r12, %r11
    subq $1, %r11
    
    cmpq %r11, %r15
    jge .Lpass2_done
    
.Lpass2_scalar_loop:
    vmovsd -8(%r14,%r15,8), %xmm0
    vmovsd (%r14,%r15,8), %xmm1
    vmovsd 8(%r14,%r15,8), %xmm2
    
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmulsd %xmm3, %xmm0, %xmm0
    
    vmovsd %xmm0, (%r13,%r15,8)
    
    incq %r15
    cmpq %r11, %r15
    jl .Lpass2_scalar_loop
    
.Lpass2_done:
    
    # Decrement outer loop counter
    decq %rbx
    jnz .Louter
    
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size jacobi1d, .-jacobi1d
