.arch corei7-avx2
.text
.globl lower_bound
.type lower_bound, @function
.align 16
lower_bound:
    # RDI = n (number of elements in sorted)
    # RSI = sorted (const long*)
    # RDX = q (number of queries)
    # RCX = keys (const long*)
    # R8  = idx (long* output)

    # ---- one-time constants -------------------------------------------------
    vpbroadcastq %rdi, %ymm8          # YMM8 = n (broadcast to all 4 lanes)

    # YMM7 = vector of 1's (0x0000...0001 in each 64-bit lane)
    vxorpd      %ymm7, %ymm7, %ymm7
    vpcmpeqd    %ymm7, %ymm7, %ymm7   # all bits 1 (32-bit lanes)
    vpsrlq      $63, %ymm7, %ymm7     # each 64-bit lane = 1

    # YMM11 = all-ones mask for vpgatherqq (MSB of each 64-bit lane = 1)
    vxorpd      %ymm11, %ymm11, %ymm11
    vpcmpeqd    %ymm11, %ymm11, %ymm11

    # ---- split q into chunks of 4 and remainder -----------------------------
    mov    %rdx, %rax                 # q
    mov    %rax, %r10
    shr    $2, %r10                   # chunk_count = q / 4
    and    $3, %rax
    mov    %rax, %r11                 # remainder = q % 4

    test   %r10, %r10
    jz     .Lscalar_start             # no full chunks

    # =========================================================================
    # Vectorized binary search: process 4 keys per iteration
    # =========================================================================
.Lvec_outer:
    # Load 4 keys (32 bytes)
    vmovdqu (%rcx), %ymm0
    add    $32, %rcx                  # advance keys pointer

    # Initialize bounds: low = 0, high = n
    vxorpd  %ymm1, %ymm1, %ymm1       # YMM1 = low = 0
    vmovdqa %ymm8, %ymm2              # YMM2 = high = n

.Lvec_iter:
    # mid = (low + high) >> 1
    vpaddq   %ymm1, %ymm2, %ymm3      # low + high
    vpsrlq   $1, %ymm3, %ymm3         # mid

    # Prepare mask for gather (all ones in destination)
    vmovdqa  %ymm11, %ymm4            # set MSBs for gather mask
    # Gather sorted[mid] values
    vpgatherqq (%rsi,%ymm3,8), %ymm4, %ymm4  # YMM4 = sorted[mid]

    # mask = (key > sorted[mid]) ? -1 : 0  (signed comparison)
    vpcmpgtq %ymm0, %ymm4, %ymm5      # YMM5 = mask (key > sorted[mid])

    # mid_plus_1 = mid + 1
    vpaddq   %ymm7, %ymm3, %ymm6      # YMM6 = mid + 1

    # low = blend(mask, mid+1, low)
    vpand    %ymm5, %ymm6, %ymm9      # mask & (mid+1)
    vpandn   %ymm5, %ymm1, %ymm10     # ~mask & low
    vpor     %ymm9, %ymm10, %ymm1     # new low

    # high = blend(mask, high, mid)
    vpand    %ymm5, %ymm2, %ymm9      # mask & high
    vpandn   %ymm5, %ymm3, %ymm10     # ~mask & mid
    vpor     %ymm9, %ymm10, %ymm2     # new high

    # Check convergence: any lane where high > low ?
    vpcmpgtq %ymm1, %ymm2, %ymm5      # high > low ?
    vmovmskpd %xmm5, %eax             # low 128 bits (2 lanes)
    vextracti128 $1, %ymm5, %xmm6     # high 128 bits
    vmovmskpd %xmm6, %edx
    or       %edx, %eax
    test     %eax, %eax
    jnz      .Lvec_iter

    # Store 4 results (low bounds)
    vmovdqu %ymm1, (%r8)
    add     $32, %r8                  # advance idx pointer

    dec     %r10
    jnz     .Lvec_outer

# =========================================================================
# Scalar binary search for remaining 1-3 keys
# =========================================================================
.Lscalar_start:
    test   %r11, %r11
    jz     .Ldone

    mov    %r11, %r9                  # remainder counter

.Lscalar_loop:
    mov    (%rcx), %rax               # load key
    add    $8, %rcx

    xor    %rdx, %rdx                 # low = 0
    mov    %rdi, %r10                 # high = n

.Lscalar_iter:
    mov    %rdx, %r11
    add    %r10, %r11
    shr    %r11                       # mid = (low + high) / 2

    cmp    (%rsi,%r11,8), %rax        # sorted[mid] vs key
    jge    .Lhigh_update

    # key > sorted[mid] -> low = mid + 1
    lea    1(%r11), %rdx
    jmp    .Lscalar_check

.Lhigh_update:
    # key <= sorted[mid] -> high = mid
    mov    %r11, %r10

.Lscalar_check:
    cmp    %rdx, %r10
    jl     .Lscalar_iter              # while low < high

    mov    %rdx, (%r8)                # store answer
    add    $8, %r8

    dec    %r9
    jnz    .Lscalar_loop

.Ldone:
    ret

.size lower_bound, .-lower_bound
