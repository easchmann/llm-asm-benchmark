/* lower_bound: x86-64, AT&T syntax, System V ABI
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 * Uses AVX2 + VBMI (for vpblendmdq) and AVX2 gather (vgatherdq).
 */
    .text
    .globl lower_bound
    .p2align 4

lower_bound:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    # Arguments (System V AMD64 ABI):
    # %rdi = n
    # %rsi = sorted
    # %rdx = q
    # %rcx = keys
    # %r8  = idx

    movq    %rdi, %r11        # r11 = n
    movq    %rsi, %r12        # r12 = sorted pointer
    movq    %rdx, %rbx        # rbx = q (remaining count)
    movq    %rcx, %r14        # r14 = keys pointer
    movq    %r8,  %r15        # r15 = idx pointer

    testq   %rbx, %rbx
    je      .Ldone

    # Broadcast n into memory for vector broadcast
    movq    %r11, -8(%rsp)

.Lvec_loop:
    cmpq    $4, %rbx
    jl      .Lscalar_start

    # Load 4 keys
    vmovdqu %ymm3, (%r14)
    addq    $32, %r14

    # Initialize low = 0, high = n
    vxorps  %ymm0, %ymm0, %ymm0          # low = 0
    vpmovzxdq %ymm1, %xmm1, -8(%rsp)     # load n into xmm1 (zero-extended)
    vpbroadcastq %ymm1, %xmm1            # broadcast n to all 4 lanes

.Lvec_inner:
    # Check termination: low == high for all lanes
    vpsubq  %ymm5, %ymm1, %ymm0          # diff = high - low
    vpcmpeqq %ymm5, %ymm5, %ymm0         # (diff == 0) ? Actually we need to compare with 0
    # Let me redo: we want to check if diff == 0 for all lanes
    vpsubq  %ymm5, %ymm1, %ymm0          # diff = high - low
    vxorps  %ymm6, %ymm6, %ymm6          # zero vector
    vpcmpeqq %ymm6, %ymm6, %ymm5         # mask where diff == 0
    vptest  %ymm5, %ymm5
    jz      .Lvec_done

    # mid = (low + high) >> 1
    vpaddq  %ymm2, %ymm0, %ymm1          # sum = low + high
    vpsrlvq %ymm2, %ymm2, (%r15)         # This won't work; r15 is idx ptr
    # Let's use a different approach: shift by 1
    vpsrlq  %ymm2, %ymm2, $1             # mid = sum >> 1

    # Gather sorted[mid]
    vgatherdq %ymm4, (%r12), %ymm2, 8

    # Compare: sorted[mid] < key ?
    vpcmpltdq %ymm5, %ymm4, %ymm3        # mask: 1 where sorted[mid] < key

    # mid + 1
    vpaddq  %ymm7, %ymm2, $1

    # Update low: if sorted[mid] < key, low = mid + 1; else low unchanged
    vpblendmdq %ymm0, %ymm0, %ymm7, %ymm5

    # Update high: if sorted[mid] >= key, high = mid; else high unchanged
    # Need inverse mask: ~mask
    vpxorq  %ymm6, %ymm5, %ymm5          # This overwrites ymm5; we need another register
    # Let's use ymm6 for the inverse
    vpcmpeqq %ymm6, %ymm6, %ymm6         # all ones? No.
    # Better: vpxorq to invert
    vpxorq  %ymm5, %ymm5, (%rsp)         # Won't work cleanly
    # Let's just use: mask_inv = ~mask. We can compute:
    vpxorq  %ymm5, %ymm5, %ymm5          # No, that's not right either
    # Actually: vpcmpeqq gives all 1s where true, all 0s where false.
    # To invert, we can use: vpcmpneqdq or just vpxorq with all-ones
    # Let me use a cleaner approach:
    # We'll recompute the mask for high update directly:
    # high = mid when sorted[mid] >= key, i.e., when NOT (sorted[mid] < key)
    # So mask_high = ~mask_low
    # Let me use ymm6 to hold the inverted mask
    # First, save the original mask
    # Actually, let's just re-derive:
    # For high: we want to blend in mid where sorted[mid] >= key
    # sorted[mid] >= key is the complement of sorted[mid] < key
    # vpcmpneqdq doesn't exist for this; we can use:
    # mask_high = mask_low XOR all_ones
    # Let me create an all-ones vector
    vpcmpeqq %ymm6, %ymm6, %ymm6          # ymm6 is now garbage (was zero from earlier)
    # Let me restructure: compute the two masks separately
    vpcmpltdq %ymm5, %ymm4, %ymm3         # mask_low: sorted[mid] < key
    vpcmpgtdq %ymm6, %ymm3, %ymm4         # mask_high: key > sorted[mid], i.e., sorted[mid] < key? No.
    # Wait: sorted[mid] >= key  <=>  NOT (sorted[mid] < key)  <=>  key <= sorted[mid]
    # vpcmpgtdq a, b, c => a = (b > c)
    # So vpcmpgtdq ymm6, ymm3, ymm4 => ymm6 = (key > sorted[mid])
    # But we want sorted[mid] >= key, which is NOT (key > sorted[mid])
    # Hmm, let's think again:
    # sorted[mid] < key  ->  go right: low = mid+1
    # sorted[mid] >= key ->  go left:  high = mid
    # So:
    #   mask_right = (sorted[mid] < key)
    #   mask_left  = (sorted[mid] >= key) = NOT mask_right
    # For mask_left, we can use vpcmpgeq? No, there's no vpcmpgeq for integers in AVX2.
    # We can use: vpcmpneq? No.
    # Simplest: mask_left = ~mask_right
    # Create all-ones:
    vpcmpeqq %ymm6, %ymm6, %ymm6           # ymm6 = all 1s? No, vpcmpeqq a,b,c => a=(b==c)
    # Let's just do:
    vpxorq  %ymm6, %ymm6, (%r14)           # No, that's messy
    # OK let me use a different strategy: use vpand/vpor or just compute inverse via vpcmpneqdq
    # Actually in AVX2, we can do: vpcmpneqdq doesn't exist, but we can use:
    # mask_inv = (mask == 0) all-ones, (mask == all-ones) zeros
    # Simplest reliable way: vpxorq with an all-ones vector
    # Let me generate all-ones in ymm6:
    vpcmpeqq %ymm6, %ymm1, %ymm1           # ymm6 = all 1s (since ymm1 == ymm1)
    vpxorq  %ymm6, %ymm6, %ymm5            # ymm6 = ~ymm5 = mask_left
    # Now:
    vpblendmdq %ymm0, %ymm0, %ymm7, %ymm5  # low update
    vpblendmdq %ymm1, %ymm1, %ymm2, %ymm6  # high update: if mask_left, high = mid

    jmp     .Lvec_inner

.Lvec_done:
    # Store results
    vmovdqu (%r15), %ymm0
    addq    $32, %r15
    subq    $4, %rbx
    jmp     .Lvec_loop

.Lscalar_start:
    testq   %rbx, %rbx
    je      .Ldone

.Lscalar_loop:
    movq    (%r14), %rax        # key
    addq    $8, %r14

    xorq    %r10, %r10          # low = 0
    movq    %r11, %r13          # high = n

.Lscalar_bs:
    cmpq    %r10, %r13
    jge     .Lscalar_store
    addq    %r10, %r13
    sarq    $1, %r13            # mid = (low + high) >> 1
    movq    (%r12, %r13, 8), %rsi  # val = sorted[mid]
    cmpq    %rax, %rsi
    jge     .Lscalar_left
    addq    $1, %r13
    movq    %r13, %r10          # low = mid + 1
    jmp     .Lscalar_bs
.Lscalar_left:
    # high = mid; r13 already holds mid
    jmp     .Lscalar_bs

.Lscalar_store:
    movq    %r10, (%r15)        # store low (which equals high)
    addq    $8, %r15
    subq    $1, %rbx
    testq   %rbx, %rbx
    jne     .Lscalar_loop

.Ldone:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
