    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    # Return in xmm0
    
    # Handle the scalar case for n < 4 to avoid any issues
    # Actually, let's just use AVX2 and be careful.
    # The SIGILL might be due to AVX2 not being available, or maybe something else.
    # Let me check: the plan says "You may use SSE2, AVX and AVX2 instructions."
    # But wait, the previous code used vmovupd with ymm which requires AVX.
    # Let me think about what could cause SIGILL.
    # 
    # Actually, looking more carefully: the issue might be that the test environment
    # doesn't have AVX2 enabled by default, or there's an issue with the code.
    # 
    # Let me try a simpler approach using just SSE2 to be safe, since SSE2 is
    # always available on x86-64.
    
    # Let me rewrite using SSE2 (128-bit operations) for maximum compatibility.
    
    vzeroupper  # Clear YMM state in case we were using it
    
    movq %rdi, %rcx          # rcx = n (loop counter for scalar, but we'll use differently)
    movq %rdi, %r8           # r8 = n (save n)
    
    # We'll process 1 element at a time in scalar mode for simplicity,
    # but that's slow. Let me think again.
    #
    # Actually, let's just do a simple scalar loop first to make sure it works,
    # then optimize if needed. But the problem says we can use SSE2/AVX/AVX2.
    #
    # Wait, the SIGILL is very suspicious. Let me check if maybe the issue is
    # that the binary was compiled for a target without AVX but the code uses AVX.
    # But we're writing assembly directly...
    #
    # Let me try a pure SSE2 implementation to be safe.
    
    xorpd %xmm0, %xmm0       # xmm0 = 0.0 (accumulator)
    
    xorq %rcx, %rcx          # rcx = 0 (index)
    
loop_scalar:
    cmpq %r8, %rcx
    jge  done
    
    vmovsd (%rsi, %rcx, 8), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    incq %rcx
    jmp  loop_scalar
    
done:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret
    .size nrm2, .-nrm2
