# dot.S - Compute dot product of two arrays
# long n, const double *x, const double *y
# Returns: double

    .text
    .globl dot
    .type dot, @function
dot:
    # System V calling convention:
    # rdi = n (long)
    # rsi = x (const double*)
    # rdx = y (const double*)
    
    # Save xmm registers that we will use
    pushq %rbp
    movq %rsp, %rbp
    
    # Zero accumulators
    vxorpd %ymm0, %ymm0, %ymm0    # ymm0 = 0.0 (vector accumulator)
    
    # Handle the main vectorized part (8 doubles at a time)
    movq %rdi, %rax               # rax = n
    movq %rax, %rcx               # rcx = n
    shrq $3, %rcx                 # rcx = n / 8 (number of 8-element chunks)
    jz .Lhandle_remainder         # if n < 8, skip vector loop
    
    xorl %r8d, %r8d               # r8 = index (i)
.Lvector_loop:
    vmovupd (%rsi,%r8,8), %ymm1   # load 8 x elements
    vmovupd (%rdx,%r8,8), %ymm2   # load 8 y elements
    vmulpd %ymm2, %ymm1, %ymm1    # ymm1 = x[i:i+7] * y[i:i+7]
    vaddpd %ymm1, %ymm0, %ymm0    # accumulate in ymm0
    addq $8, %r8                  # increment index by 8
    decq %rcx
    jnz .Lvector_loop
    
    # Horizontal sum of ymm0 (sum of all 8 lanes)
    vextractf128 $1, %ymm0, %xmm1 # xmm1 = high 4 doubles
    vaddpd %xmm1, %xmm0, %xmm0    # xmm0 = low 4 + high 4
    vpermilpd $0b01, %xmm0, %xmm1 # xmm1 = swapped halves
    vaddsd %xmm1, %xmm0, %xmm0    # xmm0 = sum of 2 halves
    vunpckhpd %xmm0, %xmm0, %xmm1 # xmm1 = high 2 doubles
    vaddsd %xmm1, %xmm0, %xmm0    # xmm0 = final scalar sum
    
    # Update pointer/index for remainder
    movq %r8, %rax                # rax = index after vector loop
    andq $-8, %rdi                # lower bound of remainder
    
.Lhandle_remainder:
    # rdi originally had n, but we use rax as current position
    movq %rdi, %rcx               # rcx = n
    subq %rax, %rcx               # rcx = remaining elements
    jz .Ldone                     # if none, we're done
    
    # Handle remaining elements (0-7) scalarly
    # We already have result in xmm0 if we went through vector loop
    # If we skipped vector loop, xmm0 initially 0
    
    # Check if we skipped vector loop entirely
    testq %rax, %rax
    jnz .Lscalar_loop_start
    vxorpd %xmm0, %xmm0, %xmm0    # ensure zero if we skipped
    
.Lscalar_loop_start:
    xorl %r8d, %r8d               # r8 = scalar index
.Lscalar_loop:
    movsd (%rsi,%rax,8), %xmm1    # load x[rax]
    movsd (%rdx,%rax,8), %xmm2    # load y[rax]
    mulsd %xmm2, %xmm1            # multiply
    addsd %xmm1, %xmm0            # add to result
    incq %rax                     # increment index
    decq %rcx
    jnz .Lscalar_loop
    
.Ldone:
    # Result is in xmm0 (double return)
    popq %rbp
    ret
    
    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
