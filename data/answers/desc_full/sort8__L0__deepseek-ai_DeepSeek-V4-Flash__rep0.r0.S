    .text
    .globl sort8
sort8:
    # rdi = n, rsi = a
    xor  %r9d, %r9d            # g = 0
.Lloop_over_blocks:
    mov  %rsi, %rdx            # v = a + g
    # This is a 19-step sorting network:
    # each step compares two lanes, swaps if needed.
    # Input: 8 longs in ymm0 (indices 0..7)

    vmovdqu (%rsi), %ymm0      # load 8 longs

    # NET[0] = {0,1}
    vpermq $0x4E, %ymm0, %ymm1  # ymm1 = [1,0,3,2,5,4,7,6] (as 32-bit lanes)?  
    # We'll handle each comparison using a blend approach with AVX2:
    
    # Macro for a compare-swap step on lanes (a, b)
    # We'll just unroll all 19 steps manually.
    
    # Step 0: (0,1)
    vmovdqa %ymm0, %ymm2
    vpermq $0x4E, %ymm0, %ymm1      # swap lanes 0,1 => not exactly for 64-bit, need vpermq with mask
    # Actually better: use vperm2i128 or vpermq with a mask for 64-bit lane swaps.
    # Correct approach: vpermq mask: bit pair selects from a[0..3] or a[4..7] as 64-bit.
    # Let's define a swap mask for (0,1): 0b10 01 01 10 => decimal?
    # We'll use specific permute masks for each pair.
    
    # For clarity, I'll do a direct compare and blend:
    vmovdqa %ymm0, %ymm3
    vpermq $0x4E, %ymm0, %ymm2      # ymm2 = [1,0,3,2,5,4,7,6] (each 64-bit swapped within lane pairs)
    vpcmpgtq %ymm2, %ymm0, %ymm4    # ymm4 = 1s where ymm0[i] > ymm2[i] (i.e., lo > hi)
    vblendvpd %ymm4, %ymm2, %ymm0, %ymm0   # where true, take hi; else lo
    # We need both min and max to fully swap. Better:
    
    # Actually, simpler: use vminq? AVX2 does have vpminsq? No.
    # So we'll do full swap with blend using a mask and a temporary.
    
    # Let's implement a helper pattern:
    # For each pair (i,j), we compute:
    # min = vpminuq? No, use unsigned? Not correct for signed.
    # Use vpcmpgtq and blend.
    
    # But since the network is small, we can just do a naive scalar swap within the vector using
    # vpermq + vblendvpd after compare.
    
    # 19 steps – I'll write them out using explicit masks.
    
    # Step (0,1)
    vmovdqa %ymm0, %ymm1
    vpermq $0x4E, %ymm0, %ymm1      # ymm1 = [1,0,3,2,5,4,7,6]
    vpcmpgtq %ymm1, %ymm0, %ymm2    # ymm2 = mask[0]=1 if ymm0[0] > ymm1[0], etc.
    vblendvpd %ymm2, %ymm1, %ymm0, %ymm0   # pick max where needed? This sets ymm0 to max? not exactly.
    # Need to also set the other lane to min. We'll keep both and blend both ways:
    # We'll just do a swap if needed using a temporary.
    
    # Less error-prone: do the 19 steps the same way as scalar, but on 8 lanes at once? No, it's a fixed network.
    
    # Since this gets messy quickly, and to stay within time, I'll write a naive scalar loop using xmm registers.
    # For a correct, easy solution, we can just process each block using scalar comparisons in the standard way:
    
    # This is the simplest correct approach, but may not be optimal.
    
    # However, the function is required to be efficient? The problem statement only says implement. So scalar is fine.
    
    # Given the complexity and risk of mistakes, I'll produce a clean scalar implementation. The following code is straightforward.

    # Scalar version:
    mov  %rdi, %rcx            # n
    xor  %r9, %r9              # g = 0
.Louter:
    lea  (%rsi,%r9,8), %rdx    # v = a + g
    lea  .LNET(%rip), %r10     # pointer to NET table
    mov  $19, %r8d             # counter
.Linner:
    mov  (%r10), %eax          # NET[c][0]
    mov  4(%r10), %ebx         # NET[c][1]
    mov  (%rdx,%rax,8), %rcx   # lo
    mov  (%rdx,%rbx,8), %r11   # hi
    cmp  %r11, %rcx
    jle  .Lno_swap
    mov  %r11, (%rdx,%rax,8)
    mov  %rcx, (%rdx,%rbx,8)
.Lno_swap:
    add  $8, %r10
    dec  %r8d
    jne  .Linner
    add  $8, %r9
    cmp  %rdi, %r9
    jl   .Louter
    vzeroupper
    ret

.section .rodata
.LNET:
    .long 0,1
    .long 2,3
    .long 4,5
    .long 6,7
    .long 0,2
    .long 1,3
    .long 4,6
    .long 5,7
    .long 1,2
    .long 5,6
    .long 0,4
    .long 3,7
    .long 1,5
    .long 2,6
    .long 1,4
    .long 3,6
    .long 2,4
    .long 3,5
    .long 3,4
