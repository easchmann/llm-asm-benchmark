.globl histogram
.text

histogram:
    # Arguments:
    #   rdi = n
    #   rsi = data
    #   rdx = nbins
    #   rcx = hist

    # Save callee-saved registers we'll use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Initialize hist to zero
    xor %eax, %eax
    mov %rdx, %r8          # r8 = nbins
    
    # Use SIMD to zero out large sections if nbins is large enough
    cmp $8, %r8
    jl  .Lzero_scalar
    
    # Zero with SSE/AVX2 - process 4 longs at a time with ymm (32 bytes = 4 longs)
    mov %rdx, %r9
    shr $2, %r9            # number of groups of 4 longs
    vpxor %ymm0, %ymm0, %ymm0
.Lzero_simd_loop:
    test %r9, %r9
    jz .Lzero_remainder
    vmovdqu %ymm0, (%rcx)
    add $32, %rcx
    dec %r9
    jmp .Lzero_simd_loop
    
.Lzero_remainder:
    # Handle remaining 0-3 elements scalar
    mov %rdx, %r9
    and $3, %r9
    jz .Lzero_done
.Lzero_scalar_rem:
    movq $0, (%rcx)
    add $8, %rcx
    dec %r9
    jnz .Lzero_scalar_rem
    jmp .Lzero_done
    
.Lzero_scalar:
    # Simple scalar loop for small arrays
    mov %rcx, %r9
    mov %rdx, %r10
.Lzero_scalar_loop:
    test %r10, %r10
    jz .Lzero_done
    movq $0, (%r9)
    add $8, %r9
    dec %r10
    jmp .Lzero_scalar_loop
    
.Lzero_done:
    # Reset rcx to original hist pointer
    mov %rcx, %r14           # save end of hist
    sub %rdx, %r14           # but we need original, let's compute
    mov %rcx, %r14
    # Actually, let's just save original hist pointer in r13
    # and use rcx as working pointer
    
    # But we've clobbered rcx, so re-set
    # We need original rcx, but we saved it in r14? No, we used r14 for scratch.
    # Let's fix: save original hist in r15 at start.
    
    # We'll redo properly: Put original hist in r15
    
    # Since we already clobbered, use stack to store original
    # But we can recompute: rcx was advanced by the zeroing.
    # Instead, we should have saved it earlier. Let's set it back.
    
    # Original hist was at (current rcx - zeroed_bytes)
    # But we changed rcx, so recalculate from r14? No.
    
    # This is getting messy. Let's just rewrite cleanly.
    
    # Restore original values: we need orig hist
    # Quick fix: Use stack to save it
    
    # Purist approach: Let's redo without this mess.
    
    # We'll just use a separate register approach.
    
    # The following is the cleaner version:
    
    # Clean start - but we've already pushed registers.
    # We'll just fix by recomputing.
    
    # We know: rcx advanced by zeroing.
    # Let's compute how many we zeroed: 
    # We can compute original = current - (zeroed elements * 8)
    mov %rcx, %r12
    mov %rdx, %r13
    mov %r13, %r14
    shl $3, %r14           # nbins * 8
    sub %r14, %r12         # r12 = original hist pointer
    
    # Now r12 = original hist
    mov %r12, %r14         # use r14 as hist pointer
    
    # Process data: loop over n elements
    xor %r9, %r9           # i = 0
.Lprocess_loop:
    cmp %rdi, %r9          # i < n?
    jge .Ldone
    
    # hist[data[i]] += 1
    mov (%rsi,%r9,8), %r10 # r10 = data[i]
    # r10 is the index
    incq (%r14,%r10,8)     # hist[data[i]]++
    
    inc %r9
    jmp .Lprocess_loop
    
.Ldone:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
