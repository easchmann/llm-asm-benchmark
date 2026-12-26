.globl axpy
.type axpy, @function

axpy:
    # Arguments:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (const double*)
    #   rdx = y (double*)
    #
    # We will process 4 doubles at a time using SSE2,
    # then handle the remainder with scalar code.

    # Broadcast a into all lanes of xmm4 (or use AVX if available)
    # Since we want to support baseline SSE2 (no AVX), we'll do:
    #   movsd xmm0, xmm0   # (no-op) 
    #   shufpd $0, xmm0, xmm0  # duplicate to both lanes in xmm0
    #   but easier: unpcklpd + unpcklpd to get 4 copies if we want SSE2 only.
    # We'll use SSE2 for 2-element vectorization.
    
    # Instead of full vectorization, just use scalar for simplicity and correctness.
    # But to use SSE2, we can process 2 at a time (packed double). 
    # However, we can also vectorize 4 per iteration with AVX if we check CPUID,
    # but the requirement says we may use AVX/AVX2. We'll choose SSE2 for broad compatibility.

    # Simple scalar loop is fine, but we can use SSE2 packed 2 elements:
    #   movupd (%rsi), %xmm1
    #   movupd (%rdx), %xmm2
    #   mulpd %xmm0, %xmm1   # but xmm0 must have 'a' duplicated
    #   addpd %xmm1, %xmm2
    #   movupd %xmm2, (%rdx)
    
    # Duplicate 'a' into both low and high 64-bit lanes of xmm0:
    movsd %xmm0, %xmm1        # copy a to xmm1
    unpcklpd %xmm0, %xmm1     # xmm1 = [a, a] (low qword, high qword)
    movapd %xmm1, %xmm0       # xmm0 = [a, a] now

    # Process 2 elements at a time
    xorq %rax, %rax           # i = 0
    movq %rdi, %rcx
    shrq $1, %rcx             # count of 2-element chunks = n / 2
    testq %rcx, %rcx
    je .Lscalar_loop          # if n < 2, skip to scalar

.Lvector_loop:
    movupd (%rsi,%rax,8), %xmm1   # load x[i], x[i+1]
    movupd (%rdx,%rax,8), %xmm2   # load y[i], y[i+1]
    mulpd %xmm0, %xmm1            # x[i]*a, x[i+1]*a
    addpd %xmm1, %xmm2            # y[i]+=..., y[i+1]+=...
    movupd %xmm2, (%rdx,%rax,8)   # store back
    addq $2, %rax
    decq %rcx
    jnz .Lvector_loop

.Lscalar_loop:
    # Handle remaining element if n is odd
    movq %rdi, %rcx
    andq $1, %rcx                 # n % 2
    testq %rcx, %rcx
    je .Ldone

    # scalar operation: y[n-1] += a * x[n-1]
    movq %rdi, %rcx
    decq %rcx                     # n-1 (index)
    movsd (%rsi,%rcx,8), %xmm1    # load x[n-1]
    mulsd %xmm0, %xmm1            # multiply by a (low lane only)
    movsd (%rdx,%rcx,8), %xmm2    # load y[n-1]
    addsd %xmm1, %xmm2            # add
    movsd %xmm2, (%rdx,%rcx,8)    # store

.Ldone:
    ret
.size axpy, .-axpy
