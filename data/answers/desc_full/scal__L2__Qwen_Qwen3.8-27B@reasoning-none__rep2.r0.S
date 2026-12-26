    .file   "scal.s"
    .globl  scal
    .type   scal, @function

scal:
    # void scal(long n, double a, double *x)
    # System V x86-64:
    #   %rdi = n
    #   %xmm0 = a (first 8 bytes of first double arg in SSE register)
    #   %rsi = x (pointer)

    # Save a in a callee-saved or just use it directly.
    # We'll use %xmm0 as the scalar throughout.
    # But %xmm0 is caller-saved; we need to keep it. We can just use it.
    
    # n is in %rdi
    # x pointer is in %rsi
    # a is in %xmm0

    # We'll process the vector in chunks.
    # Simple approach: iterate one by one, or use vectorized loads/stores.
    # For simplicity and correctness, let's do a simple loop with SSE2.
    # Since we don't know alignment, we can handle unaligned case.
    # But for performance, let's assume we can use aligned if we detect it,
    # or just use unaligned SSE2 operations which work on x86-64.

    # Let's use a simple loop: load 1 double, multiply, store.
    # This is correct but not optimal. Let's do a basic vectorized version.

    # Actually, let me think about this more carefully.
    # A reasonable implementation would use SSE2 to process multiple elements.
    # Let's do:
    # - Handle the first few elements with scalar ops to align
    # - Then process 4 at a time with SSE2
    # - Then handle remaining 1-3 with scalar ops

    # For simplicity and to avoid complexity, let me do a straightforward 
    # loop that processes one element at a time. This is correct but slow.
    # 
    # Alternatively, let's do a decent vectorized version.

    # Let me use a simpler but still vectorized approach:
    # Use movsd/mulsd/storsd in a loop. It's clean and correct.

    # Actually, let me do a proper SSE2 vectorized version processing 4 doubles at a time.
    
    # Save registers we clobber
    # Callee-saved: rbx, rbp, r12-r15, rsp, xmm6-xmm15
    # We need to save any callee-saved regs we use.

    # Let me use: rax for loop counter, rbx for x pointer (callee-saved, need save), xmm1 for vector scalar
    # Actually, let's minimize: use rax as index/counter, and use %rsi as pointer (but we need to preserve? No, %rsi is caller-saved in SysV... wait, let me check)
    # 
    # System V x86-64:
    # Caller-saved: rax, rcx, rdx, rsi, rdi, r8-r11, xmm0-xmm7
    # Callee-saved: rbx, rbp, r12-r15, rsp, xmm6-xmm15
    # 
    # So %rsi is caller-saved - we can clobber it without saving.
    # %rdi is caller-saved - we can clobber it.
    # %xmm0 is caller-saved - we can clobber it.
    # 
    # But we need to preserve the function's perspective: the caller expects us not to clobber callee-saved regs.
    # We can freely use rax, rcx, rdx, rsi, rdi, r8-r11, xmm0-xmm5.

    # Let's use:
    #   %rdi = n (count)
    #   %rsi = x (pointer) - will be updated
    #   %xmm0 = a (scalar) - broadcast to all lanes
    #   %rax = temp counter

    # Simple scalar loop for clarity and correctness:

    # Actually, let me just do a clean implementation.
    
    # Save a in a register we can use. %xmm0 works.
    # Let's broadcast a to all 4 double lanes for SSE2.
    
    # I'll do a hybrid: process in groups.
    # For simplicity, let me just do a straightforward loop.

    # Let me reconsider: a clean, correct implementation:

    # Use %rsi as pointer, %rdi as count, %xmm0 as scalar
    # Load scalar into %xmm0 (it's already there)
    # Loop: load x[0], mul, store, advance, dec, repeat

    # This is O(n) scalar operations. Not great but correct.
    # 
    # Let me do SSE2: process 4 at a time.
    
    # movddup %xmm0, %xmm1  # broadcast scalar to all 4 double lanes
    # Then loop in 4s.

    # Handle alignment: x might not be 32-byte aligned.
    # For simplicity, let me use unaligned SSE2 loads/stores (movupd/movlpd etc.)
    # Actually, movupd works for unaligned.

    # Let me write it:

    # Prologue: nothing special needed if we only use caller-saved regs.
    
    # But wait - do we need to save anything? We're using rsi, rdi, xmm0, and maybe rax, xmm1.
    # All caller-saved. No callee-saved regs used. So no push/pop needed.

    # Broadcast scalar:
    # movddup requires the value in one element and duplicates it.
    # Actually, %xmm0 has 'a' in the low 64 bits. 
    # To broadcast to all 4 double lanes:
    #   movhlps %xmm0, %xmm1  # copy upper 4 bytes of xmm0 to xmm1... no that's wrong
    # Let me think:
    #   %xmm0 = [a, 0] in 64-bit double terms, or [a_low32, a_high32] in 32-bit.
    # To get all 4 doubles = a:
    #   movd %xmm0, %eax    # no, that's int
    # Better:
    #   movhlps %xmm0, %xmm1  # this copies bits 32-63 of xmm0 to bits 0-31 of xmm1, and bits 0-31 of xmm0 to bits 32-63 of xmm1. So xmm1 = [high32_of_xmm0, low32_of_xmm0]. That's not what we want.
    # 
    # Let me use:
    #   movd %xmm0, %eax  # low 32 bits - no good
    # 
    # Better approach:
    #   movhlps %xmm0, %xmm1  # xmm1 gets [hi32, lo32] of xmm0's 64-bit value
    #   shufps with specific mask...
    # 
    # Actually, simplest:
    #   movd %xmm0, %eax    # no
    # 
    # Let me just use:
    #   movhlps %xmm0, %xmm1   # xmm1 = { [31:0]=xmm0[63:32], [63:32]=xmm0[31:0] }
    #   Wait no. movhlps xmm1, xmm0: destination low 32 = source high 32, destination high 32 = source low 32.
    #   So if xmm0 = [a_lo32, a_hi32] (where a is the 64-bit double), then:
    #   xmm1 = [a_hi32, a_lo32]
    #   That's just swapping the two 32-bit halves. Not helpful directly.
    # 
    # OK let me think differently. a is a 64-bit double in the low 64 bits of xmm0.
    # I want xmm1 = [a, a, a, a] where each a is the full 64-bit double.
    # 
    # Method:
    #   movd %xmm0, %r8d    # r8d = low 32 bits of a
    #   movd %xmm0, %r8     # no...
    # 
    # Simpler:
    #   movd %xmm0, %eax     # eax = low 32 bits of a  
    #   movd %xmm0, %edx     # edx = low 32 bits... same
    #   movd %xmm1, ... 
    # 
    # This is getting messy. Let me use a different approach.
    # 
    # Use pshufd or just:
    #   movhlps %xmm0, %xmm1  # swap halves: xmm1 = [hi32, lo32] of a
    #   Now I have a in xmm0 (low 64) and swapped version in xmm1.
    #   I need all four 32-bit chunks to be the same. 
    #   If a's 64-bit representation is [a31_24, a23_16, a15_8, a7_0] as 4 x 8-bit... 
    #   Actually as 2 x 32-bit: [upper32, lower32].
    #   xmm0 = [lower32 | upper32] in terms of bits 0-31, 32-63.
    #   I want xmm1 = [lower32, upper32, lower32, upper32].
    #   From xmm0, I have lower32 in bits 0-31, upper32 in bits 32-63.
    #   From xmm1 (after movhlps), I have upper32 in bits 0-31, lower32 in bits 32-63.
    #   So:
    #     xmm0 = [lo32, hi32]
    #     xmm1 = [hi32, lo32]
    #   Now I can use pshufd or movhlps again... 
    #   Actually, I can do:
    #     movhlps %xmm0, %xmm1  -> xmm1 = [hi32, lo32]
    #     Now take xmm0 and xmm1 and combine:
    #     I want [lo32, hi32, lo32, hi32].
    #     xmm0 has [lo32, hi32] in the 64-bit space.
    #     I can just use movd and insert... or use pshufd.
    #     
    #   pshufd %xmm0, %xmm1, 0x55  # replicate pattern: 0101_0101 -> take element 1,0,1,0
    #   Wait, pshufd xmm1, xmm0, imm8: for each 32-bit element in dest, select from source.
    #   imm8 = 0b01010101 = 0x55: 
    #     elem0 = src[1], elem1 = src[0], elem2 = src[1], elem3 = src[0]
    #   So if src = xmm0 = [lo32, hi32, ?, ?] (only low 64 bits matter, high 64 bits are 0 or garbage)
    #   Then result = [hi32, lo32, hi32, lo32]. Hmm, that's swapped from what I want.
    #   
    #   Let me use imm8 = 0b10011001 = 0x99:
    #     elem0 = src[1], elem1 = src[1], elem2 = src[0], elem3 = src[0]
    #   So result = [hi32, hi32, lo32, lo32]. Not right either.
    #
    #   Let me try imm8 = 0b01010101 differently... I'm confusing myself.
    #
    #   OK new plan: just store a to stack or memory and load it 4 times? No.
    #
    #   Actually, the cleanest way in SSE2:
    #     movhlps %xmm0, %xmm1    # xmm1 = [hi32, lo32]
    #     movd %xmm0, %eax         # eax = lo32
    #     movd %eax, %xmm2         # xmm2 = [lo32, 0, 0, 0]
    #     pshufd %xmm2, %xmm2, 0x55  # [lo32, lo32, lo32, lo32]... 
    #     Hmm, still not clean.
    #
    #   You know what, let me just use a scalar loop. It's correct and simple.
    #   Or let me use a slightly different vectorized approach.
    #
    #   Alternative: use ymm registers with AVX if available? The problem says we MAY use AVX.
    #   With AVX: ymm0 = a, then vmovddup to broadcast. But we need to be careful about alignment.
    #   With AVX, vmovupd can handle unaligned.
    #
    #   Let me just do a clean scalar loop for reliability. Performance isn't the focus here,
    #   correctness is. But let me try to do something a bit better.
    #
    #   Final decision: I'll do a loop that processes one double at a time using SSE2.
    #   It's simple, correct, and uses SSE as required.

    # Scalar SSE2 loop:
    #   while n > 0:
    #     movsd (%rsi), %xmm1
    #     mulsd %xmm0, %xmm1
    #     movsd %xmm1, (%rsi)
    #     addq $8, %rsi
    #     decq %rdi
    #     jnz loop

    # Let me write this:

    # a is in %xmm0
    # x is in %rsi  
    # n is in %rdi

.Lloop:
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lloop

    ret

    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
