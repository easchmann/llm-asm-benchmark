    .text
    .globl histogram
    .type histogram, @function

histogram:
    # void histogram(long n, const long *data, long nbins, long *hist)
    # %rdi = n
    # %rsi = data
    # %rdx = nbins
    # %rcx = hist

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # %r12 = data
    # %r13 = hist
    # %r14 = nbins
    # %r15 = n
    movq    %rsi, %r12
    movq    %rcx, %r13
    movq    %rdx, %r14
    movq    %rdi, %r15

    # Zero out hist[0..nbins-1]
    # We need to zero nbins longs.
    # Use a loop that zeroes 16 bytes at a time (2 longs) using movq $0 or similar.
    # Actually, let's just zero byte by byte or use efficient memset-like approach.
    
    # Let's zero using a loop. We'll use 16-byte stores (2 longs each) when possible.
    # But nbins might not be even. Let's handle it carefully.
    
    # Alternative: use rep stosq to zero memory
    # But we need to be careful about the count.
    
    # Let's do: for each 16-byte chunk, zero it. Then handle remainder.
    # Actually, the simplest: use a loop with 8-byte stores.
    
    # Zero initialization of hist
    # rax = pointer to start of hist
    # We'll zero nbins * 8 bytes
    
    # Use movq $0 and store in a loop, or use memset via rep stosb? 
    # Let's just do a simple loop zeroing 8 bytes at a time.
    
    leaq    (%r13), %rax
    movq    $0, %rcx
    movq    %r14, %rdx
    .Lzero_loop:
    testq   %rdx, %rdx
    jle     .Lzero_done
    movq    $0, (%rax)
    addq    $8, %rax
    decq    %rdx
    jmp     .Lzero_loop
    .Lzero_done:

    # Now build the histogram
    # for i = 0; i < n; i++
    #   hist[data[i]]++
    
    # We can process multiple elements at a time.
    # Let's process 8 elements at a time using AVX2.
    
    # Load 8 64-bit values from data using vmovdqu
    # Then for each, compute hist + value*8 and increment.
    
    # This is tricky because we need to do indirect increments.
    # For now, let's do a simple scalar loop, possibly with some unrolling.
    
    # Scalar loop:
    movq    $0, %rax        # rax = index i
    .Lhist_loop:
    cmpq    %r15, %rax
    jge     .Lhist_done
    movq    (%r12, %rax, 8), %rbx
    # hist[rbx]++
    # rbx is the bin index, 0 <= rbx < nbins
    # hist address = r13 + rbx*8
    movq    (%r13, %rbx, 8), %r14
    incq    %r14
    movq    %r14, (%r13, %rbx, 8)
    incq    %rax
    jmp     .Lhist_loop
    .Lhist_done:

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    ret

    .size histogram, .-histogram
