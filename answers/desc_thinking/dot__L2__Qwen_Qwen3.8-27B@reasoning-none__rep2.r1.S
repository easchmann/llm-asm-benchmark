    .text
    .globl dot
    .type dot, @function

dot:
    # Arguments (System V AMD64):
    #   %rdi = n (long)
    #   %rsi = x (const double *)
    #   %rdx = y (const double *)
    # Return value in %xmm0

    # Save arguments
    movq    %rdi, %rax         # n
    movq    %rsi, %r8          # x pointer
    movq    %rdx, %r9          # y pointer

    # Initialize accumulator to zero
    xorps   %xmm0, %xmm0

    # Check if n >= 4 for vector loop
    cmpq    $4, %rax
    jl      .Lremainder

.Lvector_loop:
    # We process 4 doubles (32 bytes) at a time using 128-bit SSE2 (2 doubles per xmm)
    # Actually, let's do 2 doubles at a time with xmm for simplicity and portability.
    # Or we can do 4 doubles with two xmm loads.
    # Let's do 2 doubles per iteration for cleaner SSE2.
    
    # Actually, let's do 4 doubles at a time using two 128-bit operations.
    # But 2 doubles is simpler. Let's do 2 doubles per iteration.
    
    # For 2 doubles:
    # Load x[i], x[i+1] into xmm1
    # Load y[i], y[i+1] into xmm2
    # Multiply, add to xmm0
    
    # But the feedback suggests using 128-bit ops. Let's do 2 doubles per iteration.
    # First, handle the main loop in chunks of 2 doubles.
    
    # Save n/2 for the 2-double loop
    movq    %rax, %rcx
    shrq    $1, %rcx           # rcx = n / 2

    # If n is odd, we handle the first element separately before the vector loop
    # Actually, let's handle it differently:
    # Let's do the vector loop for the largest multiple of 2, then handle remainder.
    
    # Let's redo: handle n/2 iterations of 2-double vector ops
    testq   %rcx, %rcx
    jz      .Lremainder

.Ldouble_loop:
    # Load 2 doubles from x
    movlpd  (%r8), %xmm1
    # Load 2 doubles from y
    movlpd  (%r9), %xmm2
    # Multiply
    mulpd   %xmm1, %xmm2
    # Add to accumulator
    addpd   %xmm2, %xmm0
    
    # Advance pointers by 16 bytes
    addq    $16, %r8
    addq    $16, %r9
    
    # Decrement counter
    decq    %rcx
    jnz     .Ldouble_loop

.Lremainder:
    # Handle remaining elements (n % 2 could be 0 or 1)
    # Calculate how many remain
    movq    %rax, %rcx
    andl    $1, %ecx           # rcx = n % 2

    testl   %ecx, %ecx
    jz      .Ldone

.Lscalar_loop:
    # Load one double from x
    movsd   (%r8), %xmm1
    # Load one double from y
    movsd   (%r9), %xmm2
    # Multiply
    mulsd   %xmm1, %xmm2
    # Add to accumulator (low 64 bits)
    addsd   %xmm2, %xmm0
    
    # Advance pointers
    addq    $8, %r8
    addq    $8, %r9
    
    decl    %ecx
    jnz     .Lscalar_loop

.Ldone:
    ret

    .size dot, .-dot
