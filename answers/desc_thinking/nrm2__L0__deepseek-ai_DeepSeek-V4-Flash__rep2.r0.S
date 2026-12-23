.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    # Function prologue
    pushq %rbp
    movq %rsp, %rbp
    
    # Load arguments
    # rdi = n (long)
    # rsi = x (const double*)
    
    # Initialize sum register
    vxorpd %ymm0, %ymm0, %ymm0   # ymm0 = 0.0 (accumulator)
    
    # Handle scalar tail loop
    xorl %ecx, %ecx              # loop counter = 0
    
    # Check if n >= 4
    cmpq $4, %rdi
    jl  .Ltail_loop
    
    # Vectorized loop - process 4 elements at a time
    movq %rdi, %r8               # save n
    shrq $2, %r8                 # number of vector iterations
    xorl %r9d, %r9d              # vector loop counter
    
.Lvector_loop:
    vmovupd (%rsi,%r9,8), %ymm1  # load 4 doubles from x
    vmulpd %ymm1, %ymm1, %ymm1   # square
    vaddpd %ymm1, %ymm0, %ymm0   # accumulate
    addq $4, %r9                 # increment by 4
    cmpq %r8, %r9
    jl  .Lvector_loop
    
    # Extract partial sums from ymm0
    vextractf128 $1, %ymm0, %xmm1   # get high 2 doubles
    vaddpd %xmm0, %xmm1, %xmm0      # add high and low parts
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal sum (2 results)
    
    # Convert xmm0 to scalar
    vmovsd %xmm0, %xmm1            # move lower double to xmm1
    vzeroupper                     # clear upper ymm registers
    
    # Handle remainder (n % 4)
    movq %rdi, %rax
    andq $3, %rax                  # remainder = n & 3
    testq %rax, %rax
    jz   .Lcompute_sqrt
    
    # Compute starting index for remainder
    imulq $8, %r9, %rcx
    addq %rcx, %rsi                # point to remainder start
    
    # Scalar remainder loop
    vxorpd %xmm2, %xmm2, %xmm2     # temp accumulator
.Lremainder_loop:
    vmovsd (%rsi), %xmm3
    vmulpd %xmm3, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    addq $8, %rsi                  # advance by 8 bytes
    decq %rax
    jnz  .Lremainder_loop
    
    vaddsd %xmm2, %xmm1, %xmm1     # add remainder sum
    
.Lcompute_sqrt:
    # Compute sqrt
    vsqrtsd %xmm1, %xmm1, %xmm0    # result in xmm0
    
    # Function epilogue
    vzeroupper
    leaveq
    retq

.Ltail_loop:
    # Special case: n < 4, do purely scalar
    vxorpd %xmm1, %xmm1, %xmm1     # sum = 0.0
.Lscalar_loop:
    testq %rdi, %rdi
    jz   .Lcompute_sqrt
    vmovsd (%rsi), %xmm2
    vmulpd %xmm2, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    addq $8, %rsi
    decq %rdi
    jnz  .Lscalar_loop
    jmp  .Lcompute_sqrt
    
.size nrm2, .-nrm2
.section .note.GNU-stack,"",@progbits
