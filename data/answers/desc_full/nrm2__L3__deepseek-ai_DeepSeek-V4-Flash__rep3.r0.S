.globl nrm2
.text

nrm2:
    # Input: rdi = n (long), rsi = x (const double*)
    # Output: xmm0 = sqrt(sum(x_i^2))
    # We process 4 doubles per iteration with AVX2, scalar tail for remaining.
    
    # Set up vector of zeros and constant 0 for accumulation
    vxorpd %ymm0, %ymm0, %ymm0        # ymm0 = 0 (accumulator for 4-lane)
    vxorpd %xmm1, %xmm1, %xmm1        # xmm1 = 0 (scalar accumulator for tail)
    
    # Check if we can process 4 at a time
    mov %rdi, %rax
    shr $2, %rax                      # rax = n/4 (number of full 4-element groups)
    test %rax, %rax
    jz .Ltail                         # if n < 4, go to tail
    
    # Process groups of 4
    xor %ecx, %ecx                    # loop counter for groups
.Lloop4:
    vmovupd (%rsi, %rcx, 8), %ymm2   # load 4 doubles
    vmulpd %ymm2, %ymm2, %ymm2       # square each
    vaddpd %ymm2, %ymm0, %ymm0       # accumulate
    add $4, %rcx
    dec %rax
    jnz .Lloop4
    
    # Reduce ymm0 to xmm1 (horizontal sum of 4 doubles)
    vextractf128 $1, %ymm0, %xmm2    # xmm2 = upper 2 doubles
    vaddpd %xmm2, %xmm0, %xmm0        # xmm0 = lower + upper
    vpermilpd $1, %xmm0, %xmm2       # xmm2 = swapped (high->low, low->high)
    vaddsd %xmm2, %xmm0, %xmm1       # xmm1 = sum of all 4
    
    # Process remaining elements (n % 4)
.Ltail:
    mov %rdi, %rax
    and $3, %rax                     # rax = n % 4
    cmp $1, %rax
    jb .Ldone                        # if 0, done
    # Process first tail element
    movsd (%rsi, %rcx, 8), %xmm2    # load 1 (rcx is count of full groups*4)
    mulsd %xmm2, %xmm2               # square
    addsd %xmm2, %xmm1               # accumulate
    inc %rcx
    cmp $2, %rax
    jb .Ldone
    # Process second tail element
    movsd (%rsi, %rcx, 8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    inc %rcx
    cmp $3, %rax
    jb .Ldone
    # Process third (and last) tail element
    movsd (%rsi, %rcx, 8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    
.Ldone:
    # Now xmm1 holds sum of squares. Compute sqrt.
    sqrtsd %xmm1, %xmm0
    ret
