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
    
    # Zero accumulator
    vxorpd %ymm0, %ymm0, %ymm0    # ymm0 = 0.0 (8 doubles accum)
    
    # Handle main vectorized part (8 doubles at a time)
    movq %rdi, %rcx               # rcx = n
    shrq $3, %rcx                 # rcx = n / 8 (number of full 8-element chunks)
    jz .Lhandle_remainder         # if n < 8, skip vector loop
    
    xorl %r8d, %r8d               # r8 = index (0-based)
.Lvector_loop:
    vmovupd (%rsi,%r8,8), %ymm1   # load 8 x elements
    vmovupd (%rdx,%r8,8), %ymm2   # load 8 y elements
    vmulpd %ymm2, %ymm1, %ymm1    # ymm1 = x[i:i+7] * y[i:i+7]
    vaddpd %ymm1, %ymm0, %ymm0    # accumulate in ymm0
    addq $8, %r8                  # increment index by 8
    decq %rcx
    jnz .Lvector_loop
    
    # Horizontal sum of ymm0 (sum all 8 lanes)
    # Extract high 4 doubles and add to low 4
    vextractf128 $1, %ymm0, %xmm1 # xmm1 = high 4 doubles of ymm0
    vaddpd %xmm1, %xmm0, %xmm0    # xmm0 = low4 + high4 (4 doubles sum)
    # Now sum 4 doubles in xmm0
    vpermilpd $0b01, %xmm0, %xmm1 # xmm1 = [xmm0[1], xmm0[0]] - swapped
    vaddsd %xmm1, %xmm0, %xmm0    # xmm0[0] = xmm0[0] + xmm0[1]
    vmovhlps %xmm0, %xmm0, %xmm1  # xmm1 = high 2 doubles
    vaddsd %xmm1, %xmm0, %xmm0    # xmm0[0] = sum of vector sum
    # Now xmm0[0] contains the sum of all 8 elements
    
    movq %r8, %rax                # rax = number of elements processed
    jmp .Lhandle_remainder
    
.Lhandle_remainder:
    # rax = number of elements already processed
    # remaining = n - rax
    movq %rdi, %rcx               # rcx = n
    subq %rax, %rcx               # rcx = remaining elements
    jz .Ldone                     # if none, we're done
    
    # Handle remaining elements (0-7) scalarly
    # xmm0 currently has the vector sum if we did vector loop
    # If we skipped vector loop, xmm0 = 0.0 already
    
    # Fix: if we skipped vector loop, we need to handle that
    testq %rax, %rax
    jnz .Lscalar_loop_start
    # We skipped vector loop, so xmm0 is 0.0 (from vxorpd at start)
    
.Lscalar_loop_start:
    xorl %r9d, %r9d               # r9 = scalar index (relative to rax)
.Lscalar_loop:
    movsd (%rsi,%rax,8), %xmm1    # load x[rax]
    movsd (%rdx,%rax,8), %xmm2    # load y[rax]
    mulsd %xmm2, %xmm1            # multiply
    addsd %xmm1, %xmm0            # add to result
    incq %rax                     # increment absolute index
    decq %rcx
    jnz .Lscalar_loop
    
.Ldone:
    # Result is in xmm0[0] (double return)
    ret
    
    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
