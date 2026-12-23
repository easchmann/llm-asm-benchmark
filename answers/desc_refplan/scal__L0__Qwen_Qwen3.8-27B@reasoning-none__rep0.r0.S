    .file   "scal.s"
    .globl  scal
    .type   scal, @function

scal:
    # n in rdi, x in rsi, a in xmm0
    # Save n in rcx for the scalar loop limit
    movq    %rdi, %rcx

    # Compute rax = n & -4 (multiple of 4, <= n)
    andq    $-4, %rax    # Wait, n is in rdi, we moved it to rcx. Let's recompute.
    # Actually, let me redo this carefully.
    # n is in rdi.
    # We want rax = n & -4 for the vector loop limit (number of elements to process in vector loop).
    movq    %rdi, %rax
    andq    $-4, %rax    # rax = n & -4, i.e., largest multiple of 4 <= n

    # Broadcast a from xmm0 to ymm0
    vmovsd  (%rax), %xmm0    # Wait, no. a is already in xmm0.
    # Actually, a is in xmm0. We need to broadcast it to ymm0.
    # Use vbroadcastsd from a memory location? No, a is in xmm0.
    # We can use vmovsd to get the low 64 bits, then vbroadcastsd... 
    # Actually, vbroadcastsd takes a memory operand. 
    # Alternative: use vinsertf128 or just vmulps after moving to ymm.
    # Better: use vmovsd to load a into the low lane of a ymm register, but that's scalar.
    # We can do: vmovsd xmm0 into a memory? No, let's use a different approach.
    # Actually, we can use: vmovq (%rsi), %xmm1  # load x[0]
    # but we need a broadcast.
    # Let's use: vmovsd (a temporary) ... hmm.
    # Actually, the simplest: use vbroadcastsd from a stack location, but we don't want to push.
    # Alternative: use vinsertf128 ymm0, xmm0, 0, 1  to get a in lanes 0 and 2? No, that's for 128-bit.
    # Let me think again. We have a in xmm0 (the low 64 bits of xmm0).
    # We want ymm0 = [a, a, a, a] (four 64-bit doubles).
    # We can do:
    #   vmovsd  (%rsi), %xmm1   # load x[0] (not needed for broadcast)
    # Actually, let's use:
    #   vmovapd %xmm0, %xmm1    # copy to xmm1 (not helpful)
    # 
    # The cleanest way: use vbroadcastsd from a memory location. But a is in a register.
    # We can spill a to the stack, broadcast, then clean up. Or:
    # Use: vmovsd (rsp), %xmm0  # no.
    # 
    # Actually, there's a simpler way: 
    #   vpmovm2b or similar? No.
    # 
    # Let's just use: 
    #   vmovq   %xmm0, %xmm1    # moves the low 64 bits? No, vmovq moves 64 bits.
    #   Actually, for doubles, we can do:
    #   vmovsd  (%rsp), %xmm0   # no, a is in xmm0.
    # 
    # OK, let me just push a to the stack, broadcast from there, and pop.
    # Or, even simpler: use vmulpd with a broadcast. We can create the broadcast using:
    #   vmovsd  (%rsi), %xmm1   # x[0]
    #   vmulsd  (%rsi), %xmm1   # x[0] * a? No, a is in xmm0.
    # 
    # I think the cleanest is:
    #   movq    %rsp, %rbp
    #   subq    $16, %rsp
    #   movq    %xmm0, (%rsp)   # store a to stack
    #   vbroadcastsd (%rsp), %ymm0
    #   addq    $16, %rsp
    # 
    # But that's a bit heavy. Alternatively, we can use:
    #   vinsertf128 $2, %xmm0, %xmm0, %ymm0  # This puts xmm0 in the high 128 bits of ymm0
    #   vmovapd %xmm0, %xmm1  # copy
    #   vinsertf128 $0, %xmm1, %ymm0, %ymm0  # This doesn't work as expected.
    # 
    # Actually, vinsertf128 r/m, src2, dst:
    #   vinsertf128 $0, %xmm0, %ymm0, %ymm0  # puts xmm0 into low 128 bits of ymm0
    #   vinsertf128 $2, %xmm0, %ymm0, %ymm0  # puts xmm0 into high 128 bits of ymm0
    # Wait, the immediate is 0 or 2 for 64-bit doubles? Let me check.
    # Actually, for 128-bit chunks: immediate 0 or 1.
    # So:
    #   vinsertf128 $0, %xmm0, %ymm0, %ymm0  # low 128 bits = xmm0
    #   vinsertf128 $1, %xmm0, %ymm0, %ymm0  # high 128 bits = xmm0
    # This should work! Let me use this.
    # But wait, we need to initialize ymm0 first. Let's use vmovapd to set it.
    # Actually, vinsertf128 overwrites only the selected 128-bit half, so we can do:
    #   vmovapd %xmm0, %xmm1  # not needed
    #   vmovapd (%rsi), %xmm1  # not needed
    # 
    # Let's just do:
    #   vpxor   %ymm0, %ymm0        # clear ymm0
    #   vinsertf128 $0, %xmm0, %ymm0, %ymm0
    #   vinsertf128 $1, %xmm0, %ymm0, %ymm0
    # 
    # Hmm, but vinsertf128 with $0 and $1 should work for 128-bit halves.
    # Let me verify: yes, for 256-bit YMM, immediate can be 0 or 1 for the 128-bit lanes.
    # 
    # Actually, I realize there's an even simpler approach. Since a is a double in xmm0,
    # we can just do:
    #   vmovsd  (%rsi), %xmm1   # x[0]
    #   vmulsd  %xmm0, %xmm1    # x[0] * a
    #   vmovsd  %xmm1, (%rsi)   # store back
    #   ... for scalar part
    # For the vector part, we need the broadcast. Let me just use the vinsertf128 approach.

    # Actually, let me reconsider. The plan says "ymm0 holds a broadcast to four lanes".
    # Let me just use the stack spill method, it's cleaner and less error-prone.
    
    subq    $32, %rsp        # allocate space for a and alignment
    movq    %xmm0, (%rsp)    # store a to stack
    vbroadcastsd (%rsp), %ymm0
    addq    $32, %rsp

    # Now ymm0 = [a, a, a, a]
    # Vector loop: process 4 doubles at a time
    # rax = n & -4, number of elements in vector part
    # rcx = index i (in elements)
    
    # If rax == 0, skip vector loop
    testq   %rax, %rax
    jz      .scalar

.vloop:
    # i = rcx
    # base = rsi + rcx * 8
    leaq    (%rsi, %rcx, 8), %rdx
    
    # Load 4 doubles: x[i], x[i+1], x[i+2], x[i+3]
    vmovapd (%rdx), %ymm1        # 32 bytes = 4 doubles
    
    # Multiply by a (ymm0)
    vmulpd  %ymm0, %ymm1, %ymm1
    
    # Store back
    vmovapd %ymm1, (%rdx)
    
    # Increment i by 4
    addq    $4, %rcx
    
    # Compare i with rax
    cmpq    %rcx, %rax
    jl      .vloop

    # Done with vector part
    vzeroupper
    jmp     .done

.scalar:
    # Scalar loop: i = rcx, while i < rcx (original n)
    # Actually, rcx is currently at rax (the end of vector part)
    # We need to loop while i < n (original n)
    
    # If rcx >= original n, we're done
    cmpq    %rcx, %rdi
    jge     .done

.sloop:
    leaq    (%rsi, %rcx, 8), %rdx
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm0, %xmm1
    vmovsd  %xmm1, (%rdx)
    addq    $1, %rcx
    cmpq    %rcx, %rdi
    jl      .sloop

.done:
    vzeroupper
    ret

    .size   scal, .-scal
