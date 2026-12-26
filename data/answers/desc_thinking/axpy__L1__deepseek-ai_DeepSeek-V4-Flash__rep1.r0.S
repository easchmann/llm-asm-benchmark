.globl axpy
.type axpy, @function

axpy:
    // System V: rdi=n, xmm0=a, rsi=x, rdx=y (note: rdx is 3rd arg, but 4th is y → actually rcx is 4th)
    // Let's fix: after rdi, rsi, rdx, rcx, r8, r9 for integer args; 4th is rcx? No.
    // System V: integer args in rdi, rsi, rdx, rcx, r8, r9. Floating in xmm0..7.
    // Function: long n (rdi), double a (xmm0), const double *x (rsi), double *y (rdx) — incorrect! It's 4 args: n, a, x, y. So:
    // n in rdi, a in xmm0, x in rsi, y in rdx. Actually wait: 4 integer args? No, n is int, a is double, x ptr, y ptr. So:
    // rdi=n, xmm0=a, rsi=x, rdx=y. Yes, y is in rdx (4th arg). Good.
    
    // Save callee-saved registers we use
    push %rbx
    push %r12
    
    // Use rbx as counter, r12 as pointer for x or y? We'll use vectorized loop.
    // We'll process 4 doubles at a time using SSE2 (or AVX for 4? AVX=4 doubles per vector? AVX ymm = 4 doubles. We'll use AVX if available, but we can use SSE2 to be safe. Let's use AVX for 256-bit.
    
    // Check if n >= 4 for vectorization
    mov %rdi, %rcx          // rcx = n
    mov %rsi, %r8           // r8 = x
    mov %rdx, %r9           // r9 = y
    
    // Broadcast a to all lanes
    vbroadcastsd %xmm0, %ymm1   // ymm1 = [a,a,a,a]
    
    // Main loop: process 4 elements at a time
    xor %rax, %rax              // rax = 0, index i for scalar? We'll use pointer arithmetic.
    mov %rcx, %r10              // r10 = n
    sar $2, %r10                // r10 = n/4
    test %r10, %r10
    jz .Lscalar_remainder       // if n/4 == 0, skip vector
    
    // Vector loop
    .Lvector_loop:
        // Load 4 x[i..i+3] and 4 y[i..i+3]
        vmovupd (%r8,%rax,8), %ymm2   // ymm2 = x[0..3]
        vmovupd (%r9,%rax,8), %ymm3   // ymm3 = y[0..3]
        vmulpd %ymm1, %ymm2, %ymm2   // ymm2 = a*x
        vaddpd %ymm3, %ymm2, %ymm2   // ymm2 = a*x + y
        vmovupd %ymm2, (%r9,%rax,8)   // store back
        
        add $4, %rax                  // i += 4
        dec %r10
        jnz .Lvector_loop
    
    // Remainder: 0 to 3 elements
    .Lscalar_remainder:
    mov %rcx, %r11                  // r11 = n
    and $3, %r11                    // r11 = n % 4
    test %r11, %r11
    jz .Ldone                       // if 0, done
    
    // Loop scalar for remainder
    .Lscalar_loop:
        // Compute y[i] = a*x[i] + y[i]
        movsd (%r8,%rax,8), %xmm2   // load x[i]
        mulpd? Actually we need only one element. Use mulsd.
        movsd (%r8,%rax,8), %xmm2   // x[i]
        mulsd %xmm0, %xmm2          // a*x[i]
        addsd (%r9,%rax,8), %xmm2   // + y[i]
        movsd %xmm2, (%r9,%rax,8)   // store
        
        inc %rax
        dec %r11
        jnz .Lscalar_loop
    
    .Ldone:
    vzeroupper                      // clear upper ymm bits (optional but good)
    pop %r12
    pop %rbx
    ret
.size axpy, .-axpy
