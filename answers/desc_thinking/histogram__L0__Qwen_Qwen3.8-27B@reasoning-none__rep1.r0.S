.text
.globl histogram
.type histogram, @function
histogram:
    # void histogram(long n, const long *data, long nbins, long *hist)
    # %rdi = n
    # %rsi = data
    # %rdx = nbins
    # %rcx = hist
    
    # Save callee-saved registers we might use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # %r12 = n
    # %r13 = data
    # %r14 = nbins
    # %r15 = hist
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    
    # Zero-initialize hist[0..nbins-1]
    # We'll use a loop. Since we don't know nbins at compile time, we just loop.
    # Use memset-like approach: for each bin, set to 0.
    # We can vectorize the zeroing with AVX if nbins is large enough, but let's keep it simple.
    # Actually, let's just do a scalar or vectorized zero fill.
    
    # Zero fill hist[0..nbins-1]
    # Let's use a while loop.
    # We'll use %rax as a counter for the zeroing loop.
    # But first, if nbins == 0, skip (but nbins >= 1 per spec).
    
    # Zero the histogram array
    # We can use a simple loop:
    #   for (long b = 0; b < nbins; b++) hist[b] = 0;
    
    # Let's vectorize: load 8 longs at a time (64 bytes) with VZERO or VMOVDQU of zeros.
    # Actually, we can use VMPSWDDQ or just set a register to zero and store.
    
    # Simpler: use a loop with scalar or small vector stores.
    # Let's do it with AVX: zero out 8 longs per iteration.
    
    # %r14 = nbins
    # %r15 = hist pointer
    
    # Number of full 8-long chunks
    # We'll handle the tail separately.
    
    # Let me just do a simple scalar loop for clarity and correctness:
    # Actually, let's do a vectorized approach for speed.
    
    # Zero out hist[0..nbins-1]
    # Use a register-based approach:
    
    # Let's use a loop counter in %rax
    # %rbx will hold the current index
    
    # Actually, let me just do a straightforward approach:
    # 1. Zero out hist
    # 2. Iterate through data, increment hist[data[i]]
    
    # Step 1: Zero out hist[0..nbins-1]
    # We'll use AVX to zero out 8 longs at a time.
    
    # Save %rbx for use
    # We already saved rbx, r12-r15
    
    # Zero fill loop:
    # %r14 = nbins
    # %r15 = hist
    
    # Let's compute how many 64-byte (8 long) chunks we can do
    # But since we're doing runtime, let's just loop with a counter.
    
    # I'll use a scalar loop for zeroing to keep it simple and correct:
    # for i in 0..nbins-1: hist[i] = 0
    
    # Actually, let's use a vectorized approach:
    # Create a zero vector and store it.
    
    # Let me just do a simple loop:
    # %rax = 0
    # while %rax < %r14:
    #   movq $0, (%r15, %rax, 8)
    #   inc %rax
    
    # This is O(nbins) which is fine.
    
    # But we can do better with vectorization. Let's use AVX.
    
    # Zero out using AVX:
    # %xmm0, %ymm0, %zmm0 are available (callee doesn't save them, caller expects them clobbered)
    
    # Let's do:
    # - Compute nbins / 8 * 8 = number of elements we can zero in 8-element chunks
    # - Zero those out with stores
    # - Handle the remainder with scalar stores
    
    # Actually, for simplicity and correctness, let me just do a scalar zeroing loop.
    # The main cost is in the histogram increment loop anyway.
    
    # Zero out hist
    movq $0, %rax          # index
    cmpq %r14, %rax
    je .Lzero_done
    .Lzero_loop:
        movq $0, (%r15, %rax, 8)
        incq %rax
        cmpq %r14, %rax
        jne .Lzero_loop
    .Lzero_done:
    
    # Step 2: For each element in data, increment hist[data[i]]
    # %r12 = n
    # %r13 = data
    # %r15 = hist
    
    # We'll use a loop:
    # for i = 0 to n-1:
    #   val = data[i]
    #   hist[val]++
    
    # This is inherently hard to vectorize well because of the scattered updates.
    # Let's just do a scalar loop.
    
    # But we can try to be a bit smarter. Let's just do a simple loop.
    
    movq $0, %rax          # i
    cmpq %r12, %rax
    je .Ldone
    .Lhist_loop:
        movq (%r13, %rax, 8), %rbx   # rbx = data[i]
        movq (%r15, %rbx, 8), %rcx   # rcx = hist[data[i]]
        incq %rcx
        movq %rcx, (%r15, %rbx, 8)   # hist[data[i]]++
        incq %rax
        cmpq %r12, %rax
        jne .Lhist_loop
    .Ldone:
    
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    ret
.size histogram, .-histogram

.section .note.GNU-stack,"",@progbits
