    .text
    .globl prefix_sum

# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out

prefix_sum:
    # Save callee-saved registers we use
    pushq   %rbx

    # Test if n < 4, if so go directly to scalar loop
    cmpq    $4, %rdi
    jb      .Lscalar_only

    # Vector loop: process floor(n/4) groups of 4 elements
    movq    %rdi, %rcx          # rcx = n
    shrq    $2, %rcx            # rcx = vector_count (n/4)
    movq    %rcx, %rbx          # save vector_count in rbx for later

    # Initialize vector accumulator to zero
    vpxor   %ymm0, %ymm0, %ymm0

    # Pointers: r8 = a, r9 = out
    movq    %rsi, %r8
    movq    %rdx, %r9

.Lvector_loop:
    # Load 4 longs from a
    vmovdqu (%r8), %ymm1
    # Add to running sum vector
    vpaddq  %ymm1, %ymm0, %ymm0
    # Store prefix sums to out
    vmovdqu %ymm0, (%r9)
    # Advance pointers by 32 bytes (4 longs)
    addq    $32, %r8
    addq    $32, %r9
    # Decrement loop counter
    decq    %rcx
    jnz     .Lvector_loop

    # Extract carry from last element of ymm0 (element 3)
    # Use vpextrq to get bits 192-255 into rax
    vpextrq $3, %xmm0, %rax   # but this only works on lower 128 bits!
    # We need the upper 128 bits. Instead, extract from the full ymm.
    # Use vpextrq on the upper 128-bit lane
    vextracti128 $1, %ymm0, %xmm2
    vpextrq $0, %xmm2, %rax   # element 3 is the low qword of the upper lane

    # Compute remainder = n % 4
    movq    %rdi, %rcx
    andq    $3, %rcx           # rcx = remainder (0-3)
    
    # If remainder == 0, done if vector_count > 0
    # But r8, r9 now point to end of vector-processed region
    testq   %rcx, %rcx
    jz      .Ldone

    # Scalar loop for remainder elements
    # r8 points to a[4*vector_count], r9 to out[4*vector_count]
.Lscalar_loop:
    movq    (%r8), %r10        # load a[i]
    addq    %r10, %rax         # sum += a[i]
    movq    %rax, (%r9)        # out[i] = sum
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .Lscalar_loop
    jmp     .Ldone

.Lscalar_only:
    # n < 4, process all elements scalar with sum = 0
    xorq    %rax, %rax         # sum = 0
    movq    %rsi, %r8
    movq    %rdx, %r9
    movq    %rdi, %rcx         # loop count = n
.Lscalar_only_loop:
    movq    (%r8), %r10
    addq    %r10, %rax
    movq    %rax, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .Lscalar_only_loop

.Ldone:
    # Restore callee-saved registers
    popq    %rbx
    ret
