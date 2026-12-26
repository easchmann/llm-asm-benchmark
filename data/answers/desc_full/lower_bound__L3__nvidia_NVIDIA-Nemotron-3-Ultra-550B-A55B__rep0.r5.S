.section .text
.globl lower_bound
.type lower_bound, @function
.align 16
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    # Save callee-saved register r12 for scalar loop
    push    %r12

    # Broadcast n to YMM6 (all 4 lanes)
    vmovq   %rdi, %xmm6
    vpbroadcastq %xmm6, %ymm6          # ymm6 = n

    # Broadcast 1 to YMM7 (all 4 lanes)
    movq    $1, %rax
    vmovq   %rax, %xmm7
    vpbroadcastq %xmm7, %ymm7          # ymm7 = 1

    # Process keys in chunks of 4 (AVX2 256-bit = 4 x 64-bit)
    cmp     $4, %rdx
    jl      .Lscalar_loop              # if q < 4, go to scalar loop

.Lvector_loop:
    # Load 4 keys
    vmovdqu (%rcx), %ymm0              # ymm0 = keys

    # Initialize low = 0, high = n
    vxorps  %ymm1, %ymm1, %ymm1        # ymm1 = low = 0
    vmovdqa %ymm6, %ymm2               # ymm2 = high = n

.Lbinsearch_loop:
    # mid = (low + high) >> 1 (unsigned/logical shift)
    vpaddq  %ymm1, %ymm2, %ymm3        # ymm3 = low + high
    vpsrlq  $1, %ymm3, %ymm3           # ymm3 = mid

    # Gather sorted[mid] (64-bit indices, 64-bit elements)
    # Set mask (all ones) in destination register before gather
    vpcmpeqq %ymm5, %ymm5, %ymm5       # ymm5 = all ones (mask)
    # vpgatherqq mem, index, dest  (dest provides mask via high bits, receives data)
    vpgatherqq (%rsi, %ymm3, 8), %ymm3, %ymm5  # ymm5 = sorted[mid]

    # mask = (keys > sorted[mid])  i.e., sorted[mid] < key
    vpcmpgtq %ymm5, %ymm0, %ymm5       # ymm5 = mask (all-ones where key > val)

    # mid_plus1 = mid + 1
    vpaddq  %ymm3, %ymm7, %ymm8        # ymm8 = mid + 1

    # high = (high & mask) | (mid & ~mask)
    vpandn  %ymm5, %ymm3, %ymm9        # ymm9 = mid & ~mask
    vpand   %ymm5, %ymm2, %ymm2        # ymm2 = high & mask
    vpor    %ymm9, %ymm2, %ymm2        # ymm2 = new high

    # low = (low & ~mask) | (mid_plus1 & mask)
    vpandn  %ymm5, %ymm1, %ymm9        # ymm9 = low & ~mask
    vpand   %ymm5, %ymm8, %ymm1        # ymm1 = mid_plus1 & mask
    vpor    %ymm9, %ymm1, %ymm1        # ymm1 = new low

    # Check if any low < high  (i.e., high > low signed, indices non-negative)
    vpcmpgtq %ymm1, %ymm2, %ymm10      # ymm10 = (high > low)
    vmovmskpd %ymm10, %eax             # extract sign bits (4 bits)
    test    %eax, %eax
    jnz     .Lbinsearch_loop           # continue if any lane still searching

    # Store 4 results (low holds the final index)
    vmovdqu %ymm1, (%r8)

    # Advance pointers and counters
    add     $32, %rcx                  # keys += 4
    add     $32, %r8                   # idx  += 4
    sub     $4, %rdx                   # q -= 4
    cmp     $4, %rdx
    jge     .Lvector_loop

# Scalar cleanup for remaining 1-3 keys
.Lscalar_loop:
    test    %rdx, %rdx
    jz      .Ldone

    mov     (%rcx), %r9                # key
    xor     %r10, %r10                 # low = 0
    mov     %rdi, %r11                 # high = n

.Lscalar_binsearch:
    cmp     %r10, %r11
    jle     .Lscalar_done              # if low >= high, done

    mov     %r10, %rax
    add     %r11, %rax
    shr     $1, %rax                   # mid = (low + high) / 2

    mov     (%rsi, %rax, 8), %r12      # sorted[mid] -> r12 (saved callee-saved)
    cmp     %r12, %r9
    jg      .Lscalar_low               # key > sorted[mid] => low = mid + 1

    mov     %rax, %r11                 # high = mid
    jmp     .Lscalar_binsearch

.Lscalar_low:
    lea     1(%rax), %r10              # low = mid + 1
    jmp     .Lscalar_binsearch

.Lscalar_done:
    mov     %r10, (%r8)                # store index
    add     $8, %rcx
    add     $8, %r8
    dec     %rdx
    jmp     .Lscalar_loop

.Ldone:
    pop     %r12
    ret

.size lower_bound, .-lower_bound
