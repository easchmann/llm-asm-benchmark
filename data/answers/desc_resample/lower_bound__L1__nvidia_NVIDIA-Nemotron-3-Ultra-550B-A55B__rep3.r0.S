.text
.globl lower_bound
.type lower_bound, @function
.align 16
lower_bound:
    # Arguments (System V AMD64 ABI):
    #   rdi = n (number of elements in sorted)
    #   rsi = sorted (const long*, non-decreasing)
    #   rdx = q (number of queries)
    #   rcx = keys (const long*)
    #   r8  = idx (long*, output)

    # Save original q in r9
    mov     %rdx, %r9

    # Process full chunks of 4 keys using AVX2
    shr     $2, %rdx                # rdx = q / 4 (chunk count)
    test    %rdx, %rdx
    jz      .Lscalar_cleanup        # no full chunks

    # Prepare constants
    vpcmpeqq %ymm7, %ymm7, %ymm7    # ymm7 = all ones
    vpsrlq   $63, %ymm7, %ymm7      # ymm7 = 1 in each 64-bit lane

    # Broadcast n to ymm8
    movq     %rdi, %xmm0
    vpbroadcastq %xmm0, %ymm8       # ymm8 = n

.align 16
.Lvector_loop:
    # Load 4 keys
    vmovdqu  (%rcx), %ymm0

    # Initialize low = 0, high = n
    vpxor    %ymm1, %ymm1, %ymm1    # low = 0
    vmovdqa  %ymm8, %ymm2           # high = n

.align 16
.Lbinsearch_loop:
    # mid = low + ((high - low) >> 1)
    vpsubq   %ymm1, %ymm2, %ymm3    # high - low
    vpsrlq   $1, %ymm3, %ymm3       # (high - low) >> 1
    vpaddq   %ymm1, %ymm3, %ymm3    # mid

    # mid_plus_1 = mid + 1
    vpaddq   %ymm7, %ymm3, %ymm4    # mid + 1

    # Gather sorted[mid]
    vpgatherqq (%rsi, %ymm3, 8), %ymm5

    # mask = (keys > vals) i.e. vals < keys (signed)
    vpcmpgtq %ymm5, %ymm0, %ymm6

    # low = mask ? mid+1 : low
    vblendvpd %ymm1, %ymm4, %ymm6, %ymm1
    # high = mask ? mid : high
    vblendvpd %ymm2, %ymm3, %ymm6, %ymm2

    # Check if any low < high: mask2 = (high > low)
    vpcmpgtq %ymm1, %ymm2, %ymm6
    vmovmskpd %ymm6, %eax           # extract sign bits (4 bits)
    test     %eax, %eax
    jnz      .Lbinsearch_loop

    # Store results (low)
    vmovdqu  %ymm1, (%r8)

    # Advance pointers
    add      $32, %rcx
    add      $32, %r8
    dec      %rdx
    jnz      .Lvector_loop

.Lscalar_cleanup:
    # Remaining keys: r9 & 3
    and      $3, %r9
    test     %r9, %r9
    jz       .Ldone

.align 16
.Lscalar_loop:
    # Load key
    mov      (%rcx), %r10           # key
    xor      %r11, %r11             # low = 0
    mov      %rdi, %rax             # high = n

.align 16
.Lscalar_binsearch:
    cmp      %r11, %rax
    jle      .Lscalar_binsearch_done
    mov      %rax, %rdx
    sub      %r11, %rdx
    shr      %rdx
    add      %r11, %rdx             # mid
    mov      (%rsi, %rdx, 8), %rax  # val = sorted[mid]
    cmp      %r10, %rax
    jl       .Lscalar_less          # val < key (signed)
    # val >= key: high = mid
    mov      %rdx, %rax
    jmp      .Lscalar_binsearch

.Lscalar_less:
    # val < key: low = mid + 1
    lea      1(%rdx), %r11
    jmp      .Lscalar_binsearch

.Lscalar_binsearch_done:
    mov      %r11, (%r8)            # store result
    add      $8, %rcx
    add      $8, %r8
    dec      %r9
    jnz      .Lscalar_loop

.Ldone:
    ret
.size lower_bound, .-lower_bound
