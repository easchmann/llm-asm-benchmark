    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Arguments (System V AMD64):
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rdx = x (const double *)
    #   rcx = y (double *)
    
    movq  %rdi, %rax          # rax = n (remaining count)
    # a is in xmm0, x in rdx, y in rcx
    
    # Align pointers to 32 bytes for AVX2 efficiency (optional but helps)
    # We'll handle misalignment by processing scalar elements until aligned, or just use unaligned loads.
    # For simplicity and correctness with arbitrary n, we'll use unaligned loads in the main loop.
    # But to maximize performance, let's align if possible.
    
    # Let's check if x and y are 32-byte aligned.
    # If not, process scalar elements until they are aligned, or just start scalar.
    # Actually, the simplest robust approach:
    # 1. If n < 4, do all scalar.
    # 2. Else, find how many scalar elements to process to reach alignment (if needed) or just start vector.
    # Given the complexity, and since modern CPUs handle unaligned AVX loads well,
    # we can just do the vector loop for as many full 4-element chunks as possible,
    # but we must ensure we don't read past the end.
    # The issue: if x is not 32-byte aligned, vmovupd still works correctly.
    
    # Strategy:
    # - If n >= 4, do vector loop for (n / 4) iterations? No, we need to handle the case
    #   where the last 4 elements might cross a page boundary or something, but that's not an issue.
    #   The real issue is: we can only do vector ops on 4 consecutive elements that are within bounds.
    #   Since x and y have exactly n elements, we can do vector ops on the first (n & ~3) elements,
    #   as long as the pointers are valid for 4 doubles.
    #   But wait: if x is not 32-byte aligned, vmovupd ymm, [rdx] will read 32 bytes starting at rdx.
    #   This is fine as long as those 32 bytes are within the allocated region for x.
    #   Since x has n doubles, and we're reading 4 doubles (32 bytes), we need n >= 4.
    #   So if n >= 4, we can do vector loads.
    
    # Let's use this approach:
    # 1. Let q = n / 4 (integer division). This is the number of full 4-element blocks.
    # 2. Let r = n % 4. This is the remainder.
    # 3. Process q blocks with AVX2.
    # 4. Process r elements with scalar.
    
    # But we need to be careful: the q blocks must be contiguous. Yes, they are.
    
    # Compute q and r
    shrq  $2, %rax            # rax = n / 4 = q
    # r = n - q*4 = n & 3
    # We lost the original n, but we can compute r from the original? 
    # Let's save original n or compute r differently.
    # Better: use n & 3 for remainder.
    # Let's reload n from rdi (still available)
    movq  %rdi, %rax          # rax = n again
    andq  $3, %rax            # rax = n & 3 = r (remainder)
    movq  %rax, %rbx          # rbx = r (remainder, 0-3)
    
    # Now compute q = n / 4
    shrq  %rdi, 2             # rdi = n / 4 (n is unsigned long, shr works)
    # Wait, rdi is n. Let's be careful.
    # Let's restart the logic more carefully.
    
    # Let me rewrite:
    movq  %rdi, %rax          # rax = n
    movq  %rax, %rcx          # No, rcx is y pointer! We must not clobber rcx before use.
    
    # Okay, let's use r11 (caller-saved) for temporary.
    movq  %rdi, %rax          # rax = n
    andq  $3, %rax            # rax = n & 3 = remainder
    movq  %rax, %rbx          # rbx = remainder (0-3)
    movq  %rdi, %rax          # rax = n again
    shrq  $2, %rax            # rax = n / 4 = q (number of vector iterations)
    
    # Main AVX2 loop: q iterations
    # Each iteration: process 4 doubles
    # We'll broadcast a once outside the loop to save time.
    vbroadcastsd  %xmm0, %ymm3   # ymm3 = [a, a, a, a]
    
    # If q == 0, skip to tail
    test  %rax, %rax
    je    .tail_start
    
    .avx_loop:
        vmovupd   %ymm0, (%rdx)      # ymm0 = x[0..3]
        vmulpd    %ymm3, %ymm0       # ymm0 = a * x[0..3]
        vmovupd   %ymm1, (%rcx)      # ymm1 = y[0..3]
        vaddpd    %ymm0, %ymm1       # ymm1 = y[0..3] + a*x[0..3]
        vmovupd   %ymm1, (%rcx)      # y[0..3] = result
        
        addq  $32, %rdx              # x += 4 doubles
        addq  $32, %rcx              # y += 4 doubles
        decq  %rax
        jne   .avx_loop
    
    # Tail: process rbx remaining elements (0-3)
.tail_start:
    test  %rbx, %rbx
    je    .done
    
    .tail_loop:
        movsd   %xmm1, (%rdx)        # xmm1 = x[i]
        mulsd   %xmm0, %xmm1         # xmm1 = a * x[i]
        movsd   %xmm2, (%rcx)        # xmm2 = y[i]
        addsd   %xmm1, %xmm2         # xmm2 = y[i] + a*x[i]
        movsd   %xmm2, (%rcx)        # y[i] = result
        
        addq  $8, %rdx               # x += 1 double
        addq  $8, %rcx               # y += 1 double
        decq  %rbx
        jne   .tail_loop
    
.done:
    ret
    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
