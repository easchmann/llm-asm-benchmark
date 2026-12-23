    .text
    .globl scal
    .type scal, @function
scal:
    # System V ABI:
    #   %rdi = n
    #   %xmm0 = a
    #   %rsi = x
    #
    # We need to scale x[0..n-1] by a.
    # Use SSE2 to load two doubles at a time (16 bytes),
    # multiply by a (broadcast in xmm0), and store back.
    # Handle tail if n is odd.

    # Save callee-saved registers we might clobber? 
    # Actually, we only use temporary registers.
    # Let's save %rbx, %r12, %r13, %r14, %r15 if needed, 
    # but we can use rax, rcx, rdx, r8-r11 (call-saved) and 
    # xmm0-xmm7 (call-saved in x86-64? No, in System V,
    # %xmm0-%xmm7 are caller-saved, %xmm8-%xmm15 are callee-saved).
    # So we can freely use xmm0-xmm7.
    
    # Let's use:
    #   %rdi = n
    #   %rsi = x
    #   %xmm0 = a (input)
    #   We'll load a into xmm0 and keep it there.
    
    # Strategy:
    # 1. Check if n == 0, return (though problem says n >= 1)
    # 2. Process pairs of doubles while n >= 2
    # 3. Handle remaining single double if n is odd
    
    testq %rdi, %rdi
    jle .Ldone
    
    # Load 'a' - it's already in %xmm0
    # We'll use %xmm1 to hold a as well for clarity, or just use xmm0.
    
    # Let me think again. We have a in xmm0.
    # We want to multiply x[i] by a.
    # For SSE2: 
    #   movapd  (%rsi), %xmm2
    #   mulpd   %xmm0, %xmm2
    #   movapd  %xmm2, (%rsi)
    #   addq    $16, %rsi
    #   subq    $2, %rdi
    #   cmpq    $2, %rdi
    #   jge     loop
    
    # But we need to be careful about alignment. The problem doesn't
    # guarantee 16-byte alignment of x. So we should use unaligned loads/stores.
    # Use movupd / mulpd / movupd.
    
    # Let's use:
    #   %rdi = remaining count (n)
    #   %rsi = pointer to current element
    
.Lloop:
    cmpq    $2, %rdi
    jl      .Ltail
    
    # Process two doubles
    movupd  (%rsi), %xmm2
    mulpd   %xmm0, %xmm2
    movupd  %xmm2, (%rsi)
    
    movupd  16(%rsi), %xmm2
    mulpd   %xmm0, %xmm2
    movupd  %xmm2, 16(%rsi)
    
    addq    $32, %rsi
    subq    $4, %rdi
    jmp     .Lloop
    
.Ltail:
    # Handle 0 or 1 remaining elements
    cmpq    $1, %rdi
    jl      .Ldone
    
    # One double left
    movupd  (%rsi), %xmm2
    mulpd   %xmm0, %xmm2
    movupd  %xmm2, (%rsi)
    
.Ldone:
    ret
    .size scal, .-scal
