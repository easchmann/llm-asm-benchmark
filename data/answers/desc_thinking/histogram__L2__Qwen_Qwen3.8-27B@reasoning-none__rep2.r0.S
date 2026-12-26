    .globl histogram
    .type histogram, @function

histogram:
    # void histogram(long n, const long *data, long nbins, long *hist)
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # First, zero out the hist array.
    # nbins * 8 bytes
    # We'll use a simple loop or memset-like approach.
    # Since we can't call memset, we'll do it inline.

    # Zero hist[0..nbins-1]
    # Each element is 8 bytes.
    
    # Let's save some registers
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbx

    # r12 = data
    # r13 = hist
    # r14 = nbins
    # r15 = n

    mov %rsi, %r12
    mov %rcx, %r13
    mov %rdx, %r14
    mov %rdi, %r15

    # Zero out hist array
    # nbins * 8 bytes
    # Use a loop to zero out
    # We can use rep stosq for efficiency

    mov %r13, %rdi      # rdi = destination (hist)
    mov %r14, %rcx      # rcx = count (nbins)
    xor %eax, %eax      # zero eax
    rep stosq           # zero out hist[0..nbins-1]

    # Now iterate through data and build histogram
    # For each value in data, increment hist[value]

    # Load data pointer
    # We need to iterate through n elements
    # Each element is a long (8 bytes)
    # The value tells us which bin to increment

    # Let's use a simple loop
    # r12 = data pointer, will be incremented
    # r15 = remaining count

    # Optimization: unroll or use vector operations?
    # For simplicity and correctness, let's do a scalar loop first
    # but we can add some optimization

    # Actually, let's think about this more carefully.
    # We need to random-access into hist based on data values.
    # This is hard to vectorize due to scatter/gather operations.
    # Let's do a scalar loop with some unrolling.

    # Simple scalar loop:
    # while (n > 0) {
    #     long val = *data++;
    #     hist[val]++;
    #     n--;
    # }

    # Let's unroll by 4 for some speedup

    # Check if n is large enough for unrolling
    cmp $4, %r15
    jae .Lunroll

    # Tail: handle remaining 1-3 elements
.Ltail:
    test %r15, %r15
    jz .Ldone

    movq (%r12), %rax
    add $8, %r12
    dec %r15
    incq (%r13, %rax, 8)
    jmp .Ltail

.Lunroll:
    # Unrolled by 4
.Lloop4:
    movq (%r12), %rax
    add $8, %r12
    incq (%r13, %rax, 8)

    movq (%r12), %rax
    add $8, %r12
    incq (%r13, %rax, 8)

    movq (%r12), %rax
    add $8, %r12
    incq (%r13, %rax, 8)

    movq (%r12), %rax
    add $8, %r12
    incq (%r13, %rax, 8)

    sub $4, %r15
    cmp $4, %r15
    jae .Lloop4

    # Fall through to tail
    jmp .Ltail

.Ldone:
    pop %rbx
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret

    .size histogram, .-histogram
