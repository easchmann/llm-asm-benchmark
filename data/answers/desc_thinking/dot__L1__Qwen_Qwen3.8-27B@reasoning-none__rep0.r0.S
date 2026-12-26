    .file   "dot.s"
    .globl  dot
    .type   dot, @function
    .p2align 4

dot:
    # rdi = n (long)
    # rsi = x
    # rdx = y
    # return in xmm0

    # Check if n is 0 (though spec says n >= 1, be safe)
    test    rdi, rdi
    jle     .Lreturn_zero

    # We'll handle elements in chunks.
    # Let's process 2 doubles (16 bytes) at a time with SSE2.
    # But first, let's see if we can use AVX2 for 4 doubles at a time (32 bytes).
    # We'll check for AVX2 support? Actually, the problem says we may use AVX/AVX2,
    # so we can assume they are available or we need to handle it. 
    # Since we cannot call other functions and need to be portable-ish, 
    # let's just use SSE2 which is always available in x86-64.
    # But AVX2 would be faster. Let's stick with SSE2 for simplicity and correctness,
    # or we could use AVX2 if we assume the environment supports it.
    # The problem says "You may use SSE2, AVX and AVX2 instructions."
    # This implies we can use them. But to be safe without runtime checks,
    # let's use SSE2 since it's guaranteed in x86-64.
    
    # Let's use SSE2.
    # Initialize accumulator to 0.
    xorps   xmm0, xmm0
    
    # We'll loop processing 2 elements at a time (one xmm register worth).
    # But we need to handle the case where n is odd.
    
    # Let's separate even and odd parts.
    # If n is even, we can process n/2 iterations of 2 elements each.
    # If n is odd, we process (n-1)/2 iterations of 2 elements, then 1 element.
    
    # Let's first handle any single element if n is odd.
    # Actually, it's easier to just loop with a counter.
    
    # Let's use a simple loop with SSE2.
    # We'll process pairs.
    
    mov     r8, rdi        # r8 = n
    lea     r9, [rdi - 1]  # r9 = n - 1
    
    # Check if we have at least 2 elements to process in pairs
    # We'll handle the remainder first.
    
    # If n is odd, process the last element separately? 
    # Or process from the beginning.
    
    # Let's do:
    # 1. If n is odd, process x[n-1] * y[n-1] and add to xmm0, then n--
    # 2. Process remaining n elements in pairs.
    
    test    rdi, $1
    jne     .Lhandle_odd
    
.Lhandle_even:
    # n is even
    mov     rcx, rdi       # rcx = n
    shr     rcx, 1         # rcx = n/2 iterations
    
    # rsi = x, rdx = y
    # Each iteration: load x[0], y[0], x[1], y[1]
    # multiply, add to accumulator
    
.Lloop:
    movupd  xmm1, [rsi]    # x[0], x[1]
    movupd  xmm2, [rdx]    # y[0], y[1]
    mulpd   xmm1, xmm2     # x[0]*y[0], x[1]*y[1]
    addpd   xmm0, xmm1     # accumulate
    
    add     rsi, 16
    add     rdx, 16
    dec     rcx
    jne     .Lloop
    
    jmp     .Ldone

.Lhandle_odd:
    # n is odd
    # Process the last element: x[n-1] * y[n-1]
    # x pointer to last: x + (n-1) * 8
    # y pointer to last: y + (n-1) * 8
    
    lea     rax, [rsi + rdi*8 - 8]   # &x[n-1]
    lea     rbx, [rdx + rdi*8 - 8]   # &y[n-1]
    
    movsd   xmm1, [rax]
    movsd   xmm2, [rbx]
    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1
    
    # Now process n-1 elements (which is even)
    dec     rdi
    mov     rcx, rdi
    shr     rcx, 1     # rcx = (n-1)/2 iterations
    
    # rsi and rdx still point to start
    # We'll process from the beginning
    
.Lloop2:
    movupd  xmm1, [rsi]
    movupd  xmm2, [rdx]
    mulpd   xmm1, xmm2
    addpd   xmm0, xmm1
    
    add     rsi, 16
    add     rdx, 16
    dec     rcx
    jne     .Lloop2
    
    jmp     .Ldone

.Lreturn_zero:
    xorps   xmm0, xmm0
    ret

.Ldone:
    # Sum the two halves of xmm0
    movupd  xmm1, xmm0
    punpckhpd xmm1, xmm1   # xmm1 = [s1, s1]
    addpd   xmm0, xmm1     # xmm0 = [s0+s1, s0+s1]
    # xmm0 now has the total in the low double
    ret

    .size   dot, .-dot
    .section .note.GNU-stack,"",@progbits
