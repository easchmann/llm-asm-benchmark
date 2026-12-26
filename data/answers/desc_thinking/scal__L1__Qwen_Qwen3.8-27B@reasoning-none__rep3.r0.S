    .text
    .globl scal
    .type scal, @function

scal:
    # Arguments:
    #   %rdi = n (long)
    #   %xmm0 = a (double)
    #   %rsi = x (double *)
    
    # System V calling convention for x86-64:
    #   %rdi = first integer/pointer arg
    #   %rsi = second integer/pointer arg
    #   %rdx = third integer/pointer arg
    #   %rcx = fourth integer/pointer arg
    #   %r8 = fifth
    #   %r9 = sixth
    #   Floats: %xmm0-%xmm7
    
    # So:
    #   %rdi = n
    #   %xmm0 = a
    #   %rsi = x
    
    # We need to save callee-saved registers if we use them.
    # For a simple loop, we can use:
    #   %rax = counter or index
    #   %rdx = temp
    #   %xmm1 = temp for a*x[i]
    
    # Let's use a simple loop:
    #   loop:
    #       if counter <= 0: ret
    #       load x[i]
    #       multiply by a
    #       store x[i]
    #       i++
    
    # We'll use:
    #   %rdx = i (counter, 0-indexed)
    #   %rax = n (or we can use %rdi directly, but %rdi is caller-saved? No, in System V, %rdi is caller-saved)
    #   Actually, let's just use %rcx as the loop counter and decrement from n to 0.
    
    # Save a in a callee-saved XMM register? %xmm0 is caller-saved.
    # We need 'a' throughout the loop. Let's save it in %xmm15 (callee-saved) or just reload? 
    # No, %xmm0 is an input. We can use %xmm1 as temp.
    # But %xmm0 might get clobbered if we're not careful. Let's save a to memory or in a callee-saved register.
    # Actually, the simplest approach: save a in %xmm15 (callee-saved) to preserve it.
    # Or, we can just not use %xmm0 after loading and use a different register.
    # Let's use %xmm15 for 'a' since it's callee-saved.
    
    # Actually, let's reconsider. The function is simple. Let's just:
    # 1. Save %rbp (if needed, but we don't need a frame)
    # 2. Move a from %xmm0 to %xmm15 (callee-saved)
    # 3. Loop:
    #      movsd (%rsi), %xmm1
    #      mulsd %xmm15, %xmm1
    #      movsd %xmm1, (%rsi)
    #      add $8, %rsi
    #      dec %rdx (or %rcx)
    #      jne loop
    # 4. Restore %xmm15 (it's callee-saved, but we don't need to if we didn't change it... wait, we DID change it by putting a in it)
    #    Actually, %xmm15 must be preserved. So we save the original %xmm15, put a in it, and restore at the end.
    
    # Let's do:
    #   push %rbx (not needed, but let's use general purpose registers)
    #   Actually, we don't need to push anything if we use caller-saved registers properly.
    #   But %xmm0-%%xmm7 are caller-saved, %xmm8-%%xmm15 are callee-saved.
    
    # Plan:
    #   movapd %xmm0, %xmm15  # a -> %xmm15
    #   movq %rdi, %rcx        # n -> %rcx
    #   .Lloop:
    #       movsd (%rsi), %xmm0
    #       mulsd %xmm15, %xmm0
    #       movsd %xmm0, (%rsi)
    #       addq $8, %rsi
    #       decq %rcx
    #       jne .Lloop
    #   movapd %xmm15, %xmm0   # restore? No, %xmm15 was callee-saved, we modified it.
    #   Wait, we need to restore %xmm15 to its original value. But we don't know the original value!
    #   We can't just overwrite %xmm15. We need to save it first.
    
    # Corrected plan:
    #   movapd %xmm15, %xmm16  # save %xmm15
    #   movapd %xmm0, %xmm15   # a -> %xmm15
    #   movq %rdi, %rcx
    #   .Lloop:
    #       movsd (%rsi), %xmm0
    #       mulsd %xmm15, %xmm0
    #       movsd %xmm0, (%rsi)
    #       addq $8, %rsi
    #       decq %rcx
    #       jne .Lloop
    #   movapd %xmm16, %xmm15  # restore %xmm15
    #   ret
    
    # But wait, do we need to save %xmm15? The System V ABI says callee-saved registers must be preserved.
    # Since we're modifying %xmm15, we must save and restore it.
    
    # Alternatively, we could use a caller-saved XMM register and not worry about saving, but we need 'a' throughout the loop,
    # and any caller-saved register might be clobbered... no, within our function, we control the registers.
    # We can just use %xmm1 (caller-saved) and not save it, since we don't need to preserve it for the caller.
    # But we need 'a' to survive the loop iterations. We can just load 'a' into %xmm1 once and use it.
    # %xmm1 is caller-saved, so we don't need to save/restore it.
    
    # Revised plan (simpler):
    #   movapd %xmm0, %xmm1   # a -> %xmm1 (caller-saved, no save needed)
    #   movq %rdi, %rcx       # n -> %rcx
    #   .Lloop:
    #       movsd (%rsi), %xmm0
    #       mulsd %xmm1, %xmm0
    #       movsd %xmm0, (%rsi)
    #       addq $8, %rsi
    #       decq %rcx
    #       jne .Lloop
    #   ret
    
    # This works! %xmm1 is caller-saved, so we don't need to preserve it.
    # %rcx is caller-saved, so we don't need to preserve it.
    # %rsi is caller-saved (it's an input), so we don't need to preserve it.
    
    # Let's write it:
    movapd %xmm0, %xmm1       # a -> %xmm1
    movq   %rdi, %rcx         # n -> %rcx
    .Lloop:
    movsd  (%rsi), %xmm0
    mulsd  %xmm1, %xmm0
    movsd  %xmm0, (%rsi)
    addq   $8, %rsi
    decq   %rcx
    jne    .Lloop
    ret

    .size scal, .-scal
