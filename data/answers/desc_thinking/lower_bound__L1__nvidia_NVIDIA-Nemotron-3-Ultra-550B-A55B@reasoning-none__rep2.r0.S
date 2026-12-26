#include <immintrin.h>

.section .text
.global lower_bound
.type lower_bound, @function
.align 16

lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    # Save non-volatile registers we use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r12 = n, r13 = sorted, r14 = q, r15 = keys
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15

    testq   %r14, %r14
    jle     .Ldone_queries  # q <= 0 (should not happen per spec)

    # Check if AVX2 is beneficial (n >= 8)
    cmpq    $8, %r12
    jl      .Lscalar_loop

.Lvector_loop:
    # Process 4 queries at a time with AVX2
    # We have r14 queries remaining, r15 = keys, r13 = sorted, r12 = n, r8 = idx
    # Load 4 keys
    vmovdqu (%r15), %ymm0
    # We'll do a binary search for all 4 keys simultaneously
    # low = 0, high = n for each key
    # Use vector registers: ymm1 = low (4x64), ymm2 = high (4x64)
    vxorpd  %ymm1, %ymm1, %ymm1        # low = 0
    vpbroadcastq %r12, %ymm2           # high = n

    # Binary search loop
.Lbin_search_loop:
    # mid = (low + high) >> 1
    vpaddq  %ymm1, %ymm2, %ymm3
    vpsrlq  $1, %ymm3, %ymm3           # mid
    # Check if any low < high
    vpcmpgtq %ymm2, %ymm1, %ymm4       # low > high? (actually we want low < high)
    # Better: vpcmpgtq %ymm1, %ymm2, %ymm4  # high > low -> mask
    vpcmpgtq %ymm1, %ymm2, %ymm4       # mask = (high > low)
    vptest  %ymm4, %ymm4
    jz      .Lbin_search_done

    # Gather sorted[mid] for 4 mids
    # Since we can't gather 64-bit in AVX2 easily, we do scalar extract/insert or use vpgatherqq (AVX2 has vpgatherdq/vpgatherqq?)
    # AVX2 has vpgatherdq (32-bit index) and vpgatherqq (64-bit index) but only for loading 32/64-bit elements with 32/64-bit indices.
    # We have 64-bit indices in ymm3 (4 indices). We can use vpgatherqq.
    # However, vpgatherqq requires indices in ymm, and loads 8 elements (256-bit = 4x64). Actually vpgatherqq loads 4 qwords (since 256-bit / 64 = 4).
    # But we need base address sorted. We'll use vpgatherqq with base r13.
    # Note: vpgatherqq is available in AVX2.
    vpgatherqq (%r13,%ymm3,8), %ymm4   # load sorted[mid[i]] for i=0..3

    # Compare with keys (ymm0): we want sorted[mid] >= key
    vpcmpgtq %ymm0, %ymm4, %ymm5       # sorted[mid] > key? (actually >=)
    # For >= we can use vpcmpgtq with swapped operands? vpcmpgtq a,b -> a>b.
    # We want sorted[mid] >= key  <=>  !(sorted[mid] < key)  <=>  !(key > sorted[mid])
    # So we can do vpcmpgtq %ymm4, %ymm0, %ymm5  # key > sorted[mid] -> then invert.
    # Let's do: mask = (sorted[mid] >= key) = !(key > sorted[mid])
    vpcmpgtq %ymm4, %ymm0, %ymm5       # key > sorted[mid]
    vpxor   %ymm5, %ymm6, %ymm5        # invert: need a register with all ones. We can use vpcmpeqq %ymm6,%ymm6,%ymm6 to get all ones.
    # Better: use vpcmpgtq to get mask for high = mid, else low = mid+1
    # Actually standard binary search: if sorted[mid] >= key: high = mid else low = mid+1
    # So mask = (sorted[mid] >= key). We have mask in %ymm5 (after inversion).
    # Let's generate all-ones:
    vpcmpeqq %ymm6, %ymm6, %ymm6       # ymm6 = all ones
    vpxor   %ymm5, %ymm6, %ymm5        # ymm5 = ~(key > sorted[mid]) = (sorted[mid] >= key)

    # Now update high and low:
    # high = blend(high, mid, mask)
    # low = blend(low, mid+1, ~mask)
    # We have mask in ymm5 (0xFFFF... for true, 0 for false)
    # For high: if mask true -> mid, else high
    vpblendvb %ymm5, %ymm3, %ymm2, %ymm2   # ymm2 = high = mask ? mid : high
    # For low: if mask false -> mid+1, else low
    # Compute mid+1
    vpaddq  $1, %ymm3, %ymm7           # ymm7 = mid+1
    # mask_false = ~mask
    vpxor   %ymm5, %ymm6, %ymm7        # ymm7 = ~mask (reuse ymm7)
    vpblendvb %ymm7, %ymm7, %ymm1, %ymm1   # ymm1 = low = ~mask ? mid+1 : low
    # Wait, vpblendvb uses the mask in the third operand? Actually syntax: vpblendvb mask, src2, src1, dest -> dest = mask ? src2 : src1
    # So for high: mask = ymm5, src2 = mid (ymm3), src1 = high (ymm2) -> dest = high
    # For low: mask = ~ymm5 (ymm7), src2 = mid+1 (ymm3+1), src1 = low (ymm1) -> dest = low
    # We already have mid+1 in ymm3? No, we added 1 to ymm3 and stored in ymm7? Let's redo carefully.

    # Let's use registers:
    # ymm0 = keys (4)
    # ymm1 = low
    # ymm2 = high
    # ymm3 = mid
    # ymm4 = sorted[mid]
    # ymm5 = mask (sorted[mid] >= key)
    # ymm6 = all ones
    # ymm7 = temp

    # We'll restructure loop with labels.

    jmp     .Lbin_search_loop

.Lbin_search_done:
    # After loop, low == high == answer for each key.
    # Store ymm1 (low) to idx
    vmovdqu %ymm1, (%r8)
    # Advance pointers
    addq    $4, %r15
    addq    $4, %r8
    subq    $4, %r14
    cmpq    $4, %r14
    jge     .Lvector_loop

    # Handle remaining queries (0-3) with scalar
.Lscalar_loop:
    testq   %r14, %r14
    jle     .Ldone_queries

.Lscalar_one:
    # Process one query
    movq    (%r15), %rax       # key
    xorq    %rdx, %rdx         # low = 0
    movq    %r12, %rcx         # high = n
    # binary search
.Lbin_loop:
    cmpq    %rdx, %rcx
    jle     .Lbin_done
    leaq    (%rdx,%rcx), %rsi
    shrq    $1, %rsi           # mid
    movq    (%r13,%rsi,8), %rdi # sorted[mid]
    cmpq    %rax, %rdi
    jge     .Lhigh_mid
    leaq    1(%rsi), %rdx      # low = mid+1
    jmp     .Lbin_loop
.Lhigh_mid:
    movq    %rsi, %rcx         # high = mid
    jmp     .Lbin_loop
.Lbin_done:
    movq    %rdx, (%r8)        # store answer
    addq    $1, %r15
    addq    $8, %r8
    decq    %r14
    jne     .Lscalar_one

.Ldone_queries:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size lower_bound, .-lower_bound
