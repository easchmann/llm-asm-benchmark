    .text
    .globl lower_bound

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
# Uses AVX2.

lower_bound:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments into callee-saved regs
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = sorted
    movq    %rdx, %r14          # r14 = q
    movq    %rcx, %r15          # r15 = keys
    # r8 already = idx, keep in r8

    # Initialize outer loop counter
    xorl    %ebx, %ebx          # rbx = t (current key index)

.Louter_loop:
    cmpq    %r14, %rbx          # t < q ?
    jge     .Ldone

    # Determine how many keys in this block (1..4)
    movq    %r14, %rax
    subq    %rbx, %rax          # rax = q - t
    cmpq    $4, %rax
    jg      .Lfull_block
    # else rax = remaining count, we'll mask later
    jmp     .Lblock_start

.Lfull_block:
    movq    $4, %rax            # process 4 keys

.Lblock_start:
    # Save block count for later (use rbp)
    movq    %rax, %rbp

    # Initialize low = 0, high = n for all 4 lanes
    vpxor   %ymm0, %ymm0, %ymm0          # ymm0 = low = 0
    vmovq   %r12, %xmm1
    vpbroadcastq %xmm1, %ymm1            # ymm1 = high = n

    # We will use:
    # ymm2 = mid
    # ymm3 = keys vector (loaded per block, scalar loading)
    # ymm4 = compare mask
    # ymm5 = sorted[mid] vector built manually

.Lsearch_loop:
    # Check if all active lanes have low == high
    vpcmpeqq %ymm0, %ymm1, %ymm4        # lane equal?
    # Mask out inactive lanes (those beyond block count)
    # Build mask: active lanes 0..rbp-1
    movq    %rbp, %rax
    movq    %rax, %xmm5
    vpbroadcastq %xmm5, %ymm5            # ymm5 = block_count broadcast
    # Build lane index vector: 0,1,2,3
    vmovdqa .Llane_indices(%rip), %ymm6
    vpcmpgtq %ymm6, %ymm5, %ymm6        # ymm6 = 1 for lanes < block_count (signed >)
    # Note: vpcmpgtq with ymm6 = lane_index, ymm5 = block_count
    # So actually we need block_count > lane_index
    # Let's redo properly:

    # Use simpler: compare lane_index >= block_count -> inactive lanes
    vmovdqa .Llane_indices(%rip), %ymm6
    vpcmpgtq %ymm5, %ymm6, %ymm7        # ymm7 = lane_index > block_count? (for index > count-1)
    # Actually we want lane_index < block_count -> active. So invert.
    vpcmpeqq %ymm7, %ymm7, %ymm7        # all 1s
    vpxor    %ymm7, %ymm7, %ymm7         # zero
    # This is getting messy. Instead, we will just set inactive lanes to low=high=n+1 so they are done.
    # But simpler: we already have ymm4 = (low==high). For inactive lanes, we force them equal later.

    # For now: just test if all active lanes done.
    # We'll compute a mask for active lanes differently:
    # Use rbp as block count, generate a vector with lane indices 0..3
    # Set rbp in a vector, then use vpcmpgtq to get lane < rbp
    movq    %rbp, %rax
    vmovq   %rax, %xmm5
    vpbroadcastq %xmm5, %ymm5            # ymm5 = block_count broadcast
    vmovdqa .Llane_indices(%rip), %ymm6  # ymm6 = [0,1,2,3]
    vpcmpgtq %ymm6, %ymm5, %ymm6        # ymm6 = (block_count > lane_index) ? 1 : 0  (sign)
    # Actually vpcmpgtq operates signed: ymm6 = (ymm5 > ymm6), which is block_count > lane_index
    # Good. ymm6 = mask for active lanes (1 if active, 0 if not)
    vpand    %ymm4, %ymm6, %ymm4        # keep only active lanes where low==high
    vmovmskpd %ymm4, %eax               # get high bits of each 128-bit lane
    andl    $15, %eax                   # only low 4 bits matter
    cmpl    $15, %eax                   # if all 4 active lanes are done
    je      .Lstore_results

    # Compute mid = (low + high) >> 1
    vpaddq  %ymm0, %ymm1, %ymm2
    vpsrlq  $1, %ymm2, %ymm2            # logical shift (works for non-negative)

    # Extract each lane's mid and do scalar loads
    # Lane 0
    vmovq   %xmm2, %rax
    movq    %r13, %rcx
    movq    (%rcx,%rax,8), %r9          # sorted[mid0]
    vmovq   %r9, %xmm7

    # Lane 1
    vpextrq $1, %xmm2, %rax
    movq    (%rcx,%rax,8), %r9
    vpinsrq $1, %r9, %xmm7, %xmm7

    # Lane 2 (extract from second 128-bit)
    vextracti128 $1, %ymm2, %xmm3
    vmovq   %xmm3, %rax
    movq    (%rcx,%rax,8), %r9
    vpinsrq $2, %r9, %xmm7, %xmm7

    # Lane 3
    vpextrq $1, %xmm3, %rax
    movq    (%rcx,%rax,8), %r9
    vpinsrq $3, %r9, %xmm7, %xmm7

    # Build vector of keys for this block
    # We'll load from keys[t], keys[t+1], ... but masked later.
    # Load key0
    movq    %r15, %rcx
    movq    (%rcx,%rbx,8), %r9
    vmovq   %r9, %xmm8
    # key1
    leaq    1(%rbx), %rax
    movq    (%rcx,%rax,8), %r9
    vpinsrq $1, %r9, %xmm8, %xmm8
    # key2
    leaq    2(%rbx), %rax
    movq    (%rcx,%rax,8), %r9
    vpinsrq $2, %r9, %xmm8, %xmm8
    # key3 (only if block_cnt>3, else we ignore)
    leaq    3(%rbx), %rax
    movq    (%rcx,%rax,8), %r9
    vpinsrq $3, %r9, %xmm8, %xmm8

    # Compare sorted[mid] >= key  -> use signed comparison
    # We want: if sorted[mid] >= key then high = mid else low = mid+1
    vpcmpgtq %xmm8, %xmm7, %ymm9        # ymm9 = (sorted[mid] > key) ? 1 : 0  (signed >)
    # also need equality case: add separate compare
    vpcmpeqq %xmm7, %xmm8, %ymm10      # ymm10 = (sorted[mid] == key)
    vorpd    %ymm9, %ymm10, %ymm9      # ymm9 = (>=)

    # Now update: if cmp_mask=1 -> high=mid, else low=mid+1
    # We'll use blendv: ymm0 = low, ymm1 = high
    # new_high = blend(mid, high, cmp)
    # new_low  = blend(mid+1, low, cmp)
    vpaddq   %ymm0, %ymm1, %ymm2       # reuse ymm2 for mid+1? Actually we have mid in ymm2
    vpaddq   %ymm2, .Lone(%rip), %ymm10 # ymm10 = mid+1
    # Wait we need mid+1 for low
    vmovdqa  .Lone(%rip), %ymm11
    vpaddq   %ymm2, %ymm11, %ymm10     # ymm10 = mid+1
    # Now blend:
    vpblendvb %ymm9, %ymm2, %ymm1, %ymm1  # high = cmp ? mid : high
    vpblendvb %ymm9, %ymm10, %ymm0, %ymm0 # low = cmp ? mid+1 : low

    # Mask inactive lanes: force low=high (so they are done)
    # For inactive lanes, set low = high = n (any value)
    # We'll just set them to n
    vmovq   %r12, %xmm4
    vpbroadcastq %xmm4, %ymm4          # ymm4 = n
    # Use ymm6 (active mask) to blend: active->keep current, inactive->n
    vpblendvb %ymm6, %ymm0, %ymm4, %ymm0  # low = active ? low : n
    vpblendvb %ymm6, %ymm1, %ymm4, %ymm1  # high = active ? high : n

    jmp     .Lsearch_loop

.Lstore_results:
    # All active lanes have low == high; store results
    # Extract low values and store to idx[t+j]
    # Lane 0
    vmovq   %xmm0, %rax
    movq    %rax, (%r8,%rbx,8)
    # Lane 1
    vpextrq $1, %xmm0, %rax
    leaq    1(%rbx), %rcx
    movq    %rax, (%r8,%rcx,8)
    # Lane 2
    vextracti128 $1, %ymm0, %xmm1
    vmovq   %xmm1, %rax
    leaq    2(%rbx), %rcx
    movq    %rax, (%r8,%rcx,8)
    # Lane 3
    vpextrq $1, %xmm1, %rax
    leaq    3(%rbx), %rcx
    movq    %rax, (%r8,%rcx,8)

    # Advance t by block count (rbp)
    addq    %rbp, %rbx
    jmp     .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
.align 32
.Llane_indices:
    .quad 0, 1, 2, 3
.Lone:
    .quad 1, 1, 1, 1
    .section .note.GNU-stack,"",@progbits
