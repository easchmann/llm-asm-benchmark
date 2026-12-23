    .text
    .globl histogram
    .type histogram, @function

/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 * Arguments:
 *   rdi: n
 *   rsi: data
 *   rdx: nbins
 *   rcx: hist
 */
histogram:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers for persistence
    # Note: rdx (nbins) needs to be preserved for the clear loop, but its role 
    # changes later. We will load nbins into rbx later if not needed earlier.
    movq    %rdi, %r8          # r8 = n
    movq    %rsi, %r9          # r9 = data
    movq    %rcx, %r15         # r15 = hist

    # ---------------------------------------------------------
    # Part 1: Zero out history array
    # rdx = nbins (count), r15 = hist (pointer)
    # ---------------------------------------------------------
    testq   %rdx, %rdx
    jle     .Lclear_done       # Safety check if nbins <= 0 (though req says >= 1)

    movq    %r15, %rdi         # Destination pointer for clear loop / rep stosq
    movq    %rdx, %rcx         # Count for clear loop
    
    # Use `rep stosq` to zero memory efficiently
    xorq    %rax, %rax         # Value to store = 0
    rep     stosq

.Lclear_done:
    # ---------------------------------------------------------
    # Part 2: Build histogram
    # We process elements in chunks of 4 to reduce loop overhead.
    # ---------------------------------------------------------
    
    # Check if n >= 4
    cmpq    $4, %r8
    jl      .Lremainder_scalar

    # Calculate how many full iterations of the vector loop we can do
    movq    %r8, %rcx
    shrq    $2, %rcx           # rcx = n / 4 (number of quad-units to process)
    andq    $3, %r8            # r8 = n % 4 (remainder count)

.Lvector_loop:
    # Load 4 data values: data[i], data[i+1], data[i+2], data[i+3]
    movdqu  (%r9), %ymm0
    
    # Extract indices to integer registers
    # Because the array is large and indices are sparse, scalar increments
    # generally perform better than vector gather instructions on x86.
    vmovq   %xmm0, %rbx        # Extract data[0]
    pextrq  $1, %xmm0, %rax    # Extract data[1]
    pextrq  $2, %xmm0, %r10    # Extract data[2]
    pextrq  $3, %xmm0, %r11    # Extract data[3]

    # Increment histogram bins
    incq    (%r15, %rbx, 8)
    incq    (%r15, %rax, 8)
    incq    (%r15, %r10, 8)
    incq    (%r15, %r11, 8)

    # Advance data pointer by 4 elements (32 bytes)
    addq    $32, %r9
    
    decq    %rcx
    jnz     .Lvector_loop

.Lremainder_scalar:
    # Process remaining elements (0 to 3 left in r8)
    testq   %r8, %r8
    jz      .Ldone

.Lscalar_loop:
    movq    (%r9), %rax        # Load data[i]
    incq    (%r15, %rax, 8)    # hist[data[i]]++
    
    addq    $8, %r9            # Advance pointer
    decq    %r8
    jnz     .Lscalar_loop

.Ldone:
    # Restore stack
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size histogram, .-histogram
