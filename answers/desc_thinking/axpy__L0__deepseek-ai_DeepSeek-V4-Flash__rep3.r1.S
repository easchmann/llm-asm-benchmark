.globl axpy
.type axpy, @function

axpy:
    # System V: rdi = n, xmm0 = a, rsi = x, rdx = y
    testq   %rdi, %rdi
    jle     .Ldone              # if n <= 0, return

    # Broadcast a into all lanes of a vector register
    vbroadcastsd %xmm0, %ymm2   # ymm2 = {a, a, a, a}

    xorl    %eax, %eax          # i = 0

    # Check for vectorizable length (multiples of 4)
    movq    %rdi, %r8
    andq    $-4, %r8            # r8 = n & ~3 (largest multiple of 4 ≤ n)
    cmpq    $4, %r8
    jl      .Lscalar            # if < 4 elements, skip vector loop

    # Vector loop: process 4 doubles per iteration
.Lvector:
    vmovupd (%rsi,%rax,8), %ymm0   # load 4 x[i] values
    vmovupd (%rdx,%rax,8), %ymm1   # load 4 y[i] values
    vfmadd231pd %ymm2, %ymm0, %ymm1  # ymm1 = a*x + y
    vmovupd %ymm1, (%rdx,%rax,8)   # store result back
    addq    $4, %rax               # i += 4
    cmpq    %r8, %rax              # check if done with vector part
    jl      .Lvector

    # Handle remaining elements scalar
.Lscalar:
    cmpq    %rdi, %rax
    jge     .Ldone

    # Use xmm3 for x[i], xmm4 for a*x, xmm5 for result
    vmovddup %xmm0, %xmm5          # xmm5 = {a, a} (but we only need low)
    # Actually, better: just use %xmm0 directly since it's not modified in scalar loop
    # But we destroyed xmm0 in the vector loop! Need to reload a
    # Save a in a register we don't touch
    # Alternative: use a general-purpose register to store a's bits
    # But simpler: just re-broadcast from memory? No, we don't have memory of a.
    # The issue: xmm0 was overwritten by vmovupd in the vector loop.
    # So we need to preserve a. Let's store a in xmm5 at the start and use that.
    
    # Restart: fix at the beginning
    # Actually since we already have the bug, let's just reload a
    # We need to get a from the original call. Let's use a different approach.
    
    # Let me redo this properly:
    # At entry: xmm0 = a. We broadcast it to ymm2.
    # In vector loop we use ymm0, ymm1 - that's fine.
    # For scalar loop, we need a. But xmm0 is now clobbered.
    # Solution: keep a in xmm5 at the start.
    
    # Proper fix: at entry, copy xmm0 to xmm5
    # Then broadcast xmm0 to ymm2
    # Vector loop uses ymm0, ymm1
    # Scalar loop uses xmm5 for a
    
    # But the code above already clobbered xmm0. Let me rewrite cleanly.
    
    # Clean version:
    # At entry: rdi=n, xmm0=a, rsi=x, rdx=y
    
    # Save a in xmm5 for later scalar use
    vmovapd %xmm0, %xmm5
    
    # Broadcast a to ymm2
    vbroadcastsd %xmm0, %ymm2
    
    testq   %rdi, %rdi
    jle     .Ldone
    
    xorl    %eax, %eax
    
    movq    %rdi, %r8
    andq    $-4, %r8
    cmpq    $4, %r8
    jl      .Lscalar
    
.Lvector:
    vmovupd (%rsi,%rax,8), %ymm0
    vmovupd (%rdx,%rax,8), %ymm1
    vfmadd231pd %ymm2, %ymm0, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %r8, %rax
    jl      .Lvector
    
.Lscalar:
    cmpq    %rdi, %rax
    jge     .Ldone
    
.Lscalar_loop:
    vmovsd  (%rsi,%rax,8), %xmm3   # load x[i]
    vmulsd  %xmm5, %xmm3, %xmm4    # a * x[i] (using saved a in xmm5)
    vaddsd  (%rdx,%rax,8), %xmm4, %xmm4  # + y[i]
    vmovsd  %xmm4, (%rdx,%rax,8)   # store y[i]
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lscalar_loop
    
.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy
