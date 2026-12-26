    .text
    .globl lower_bound

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V calling convention:
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx

lower_bound:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    movq    %rdi, %r15          # r15 = n
    movq    %rsi, %r14          # r14 = sorted
    movq    %rcx, %rbx          # rbx = keys
    movq    %r8,  %r12          # r12 = idx
    movq    %rdx, %r13          # r13 = q (original)

    # Compute number of full groups (q / 4) and remainder (q % 4)
    movq    %rdx, %rax
    shrq    $2, %rax            # rax = q / 4
    movq    %rax, %rcx          # rcx = group counter
    movq    %rdx, %rdx
    andq    $3, %rdx            # rdx = q % 4 (remainder)

    # If no full groups, skip vectorized loop
    testq   %rcx, %rcx
    jz      .Lprocess_remainder

    # ==================== Vectorized processing of 4 keys ====================
    # Each iteration processes 4 keys, using AVX2 binary search

.Lgroup_loop:
    # Load 4 keys into ymm0
    vmovdqu (%rbx), %ymm0       # ymm0 = [key0, key1, key2, key3]

    # Initialize ylo = {0,0,0,0}, yhi = {n,n,n,n}
    vpxor   %ymm1, %ymm1, %ymm1 # ymm1 = lo = zeros
    vmovdqu %ymm1, %ymm2        # ymm2 = hi = copy of lo (will fill with n)

    # Broadcast n to all 4 lanes of ymm2
    vpbroadcastq %r15, %ymm2    # ymm2 = [n, n, n, n]

    # Active mask: ymm3 = comparison lo < hi (all ones where active)
    vpcmpltq %ymm1, %ymm2, %ymm3  # ymm3 = (lo < hi) ? -1 : 0

    # Main binary search loop - continue while any lane is active
.Lbinary_loop:
    # Check if any lane still active
    vptest   %ymm3, %ymm3
    jz       .Lbinary_done

    # Compute mid = (lo + hi) >> 1
    vpaddq   %ymm1, %ymm2, %ymm4    # ymm4 = lo + hi
    vpsrlq   $1, %ymm4, %ymm5       # ymm5 = mid = (lo + hi) >> 1

    # Gather sorted[mid] for each lane
    # Set mask for gather (all ones)
    vpcmpeqd %ymm6, %ymm6, %ymm6   # ymm6 = all ones (mask)
    vpgatherqq (%r14,%ymm5,8), %ymm6  # ymm6 = [sorted[mid0], sorted[mid1], ...]

    # Compare: key > sorted[mid] -> update lo = mid+1, else hi = mid
    # ymm7 = (key > sorted[mid]) ? -1 : 0
    vpcmpgtq %ymm6, %ymm0, %ymm7   # ymm7 = (ymm0 > ymm6) = (key > sorted[mid])

    # Compute mid+1
    vpaddq   %ymm5, %ymm5, %ymm8   # ymm8 = mid + mid (temp)
    vpaddq   %ymm5, %ymm5, %ymm8   # ignore, just use vpaddq for +1
    # Actually do: ymm8 = mid + 1
    vpcmpeqd %ymm8, %ymm8, %ymm8   # ymm8 = all ones (as -1)
    vpsubq   %ymm8, %ymm5, %ymm8   # ymm8 = mid - (-1) = mid + 1
    # Wait, ymm8 = all ones = -1, so mid - (-1) = mid+2? No: mid - (-1) = mid+1
    # Let's redo: vpsubq -1 from mid => mid + 1. Yes correct.

    # For lanes where key > sorted[mid]: new lo = mid+1 (ymm8), hi unchanged (ymm2)
    # For other lanes: new hi = mid (ymm5), lo unchanged (ymm1)
    # Use blendv: ymm1 (lo) = blend(mid+1, lo, mask=key>sorted[mid])
    #             ymm2 (hi) = blend(hi, mid, mask=!key>sorted[mid])
    # Note: ymm7 has -1 where key>sorted[mid], 0 otherwise
    # We need to invert mask for hi update
    vpxor    %ymm7, %ymm3, %ymm9   # ymm9 = ~ymm7 & active (for hi update)

    # Update lo: blend ymm1 with ymm8 where ymm7 has -1
    vpblendvb %ymm7, %ymm8, %ymm1, %ymm1  # ymm1 = (ymm7) ? ymm8 : ymm1

    # Update hi: blend ymm2 with ymm5 where ymm9 has -1
    vpblendvb %ymm9, %ymm5, %ymm2, %ymm2  # ymm2 = (ymm9) ? ymm5 : ymm2

    # Recompute active: lo < hi
    vpcmpltq %ymm1, %ymm2, %ymm3

    jmp     .Lbinary_loop

.Lbinary_done:
    # Store results (lo vectors) to idx
    vmovdqu %ymm1, (%r12)

    # Advance pointers and decrement group counter
    addq    $32, %rbx           # keys += 4
    addq    $32, %r12           # idx += 4
    decq    %rcx
    jnz     .Lgroup_loop

# ==================== Process remainder (rdx keys) ====================
.Lprocess_remainder:
    testq   %rdx, %rdx
    jz      .Ldone

    # Scalar binary search for each remaining key
.Lrem_loop:
    # Load current key into rax
    movq    (%rbx), %rax        # rax = key

    # Binary search: low = 0, high = n
    xorl    %r9d, %r9d          # r9 = lo = 0
    movq    %r15, %r10          # r10 = hi = n

.Lrem_binary:
    cmpq    %r9, %r10
    jle     .Lrem_binary_done   # while lo < hi

    # mid = (lo + hi) / 2
    movq    %r10, %r11
    subq    %r9, %r11
    shrq    $1, %r11
    addq    %r9, %r11            # r11 = mid

    # Load sorted[mid]
    movq    (%r14,%r11,8), %rdi  # rdi = sorted[mid]

    # If sorted[mid] < key, lo = mid+1; else hi = mid
    cmpq    %rax, %rdi
    jge     .Lrem_else
    # sorted[mid] < key: lo = mid+1
    leaq    1(%r11), %r9
    jmp     .Lrem_binary
.Lrem_else:
    # sorted[mid] >= key: hi = mid
    movq    %r11, %r10
    jmp     .Lrem_binary

.Lrem_binary_done:
    # Store result (lo) to idx
    movq    %r9, (%r12)

    # Advance pointers and decrement remainder counter
    addq    $8, %rbx
    addq    $8, %r12
    decq    %rdx
    jnz     .Lrem_loop

# ==================== Cleanup and return ====================
.Ldone:
    vzeroupper                     # Clear upper parts of YMM registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
