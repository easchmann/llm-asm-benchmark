.section .text
.globl lower_bound
.type lower_bound, @function
.align 16

lower_bound:
    # Save callee-saved register for remainder counter
    push %r12

    # Arguments:
    # RDI = n (long)
    # RSI = sorted (const long*)
    # RDX = q (long)
    # RCX = keys (const long*)
    # R8  = idx (long*)

    # Compute vector iteration count (q/4) and remainder (q%4)
    mov %rdx, %r9          # q
    mov %r9, %r12          # save q in R12
    shr $2, %r9            # R9 = q/4 (vector iterations)
    and $3, %r12           # R12 = q%4 (remainder)

    # Preload constants into YMM registers
    # YMM10 = broadcast n
    vpbroadcastq %rdi, %ymm10
    # YMM11 = broadcast 1 (for mid+1)
    vpcmpeqq %ymm11, %ymm11, %ymm11   # all ones
    vpsrlq $63, %ymm11, %ymm11        # each 64-bit lane = 1

    # Vectorized loop: process 4 keys at a time
    test %r9, %r9
    jz .Lremainder

.Lvector_loop:
    # Load 4 keys (unaligned)
    vmovdqu (%rcx), %ymm0
    add $32, %rcx

    # Initialize low = 0, high = n
    vxorpd %ymm1, %ymm1, %ymm1       # YMM1 = low = 0
    vmovdqa %ymm10, %ymm2            # YMM2 = high = n

    # Binary search loop
.Lbinloop:
        # mid = (low + high) >> 1
        vpaddq %ymm1, %ymm2, %ymm3
        vpsrlq $1, %ymm3, %ymm3

        # Prepare mask for gather (all ones)
        vpcmpeqq %ymm4, %ymm4, %ymm4   # YMM4 = mask = -1
        # Gather sorted[mid] (scale 8 because long is 8 bytes)
        vpgatherqq (%rsi, %ymm3, 8), %ymm4   # YMM4 = sorted[mid]

        # Compare keys > sorted_mid -> mask = (keys > sorted_mid) ? -1 : 0
        vpcmpgtq %ymm0, %ymm4, %ymm5   # YMM5 = mask

        # mid_plus1 = mid + 1
        vpaddq %ymm3, %ymm11, %ymm8

        # Update low = (low & ~mask) | (mid_plus1 & mask)
        vandn %ymm5, %ymm1, %ymm6      # YMM6 = low & ~mask
        vand %ymm5, %ymm8, %ymm7       # YMM7 = mid_plus1 & mask
        vor %ymm6, %ymm7, %ymm1        # YMM1 = new low

        # Update high = (high & mask) | (mid & ~mask)
        vand %ymm5, %ymm2, %ymm6       # YMM6 = high & mask
        vandn %ymm5, %ymm3, %ymm7      # YMM7 = mid & ~mask
        vor %ymm6, %ymm7, %ymm2        # YMM2 = new high

        # Check if any low < high (i.e., high > low)
        vpcmpgtq %ymm2, %ymm1, %ymm9   # YMM9 = (high > low) ? -1 : 0
        vmovmskpd %ymm9, %eax          # extract sign bits (4 bits)
        test %eax, %eax
        jnz .Lbinloop

    # Store 4 results (low == high)
    vmovdqu %ymm1, (%r8)
    add $32, %r8

    dec %r9
    jnz .Lvector_loop

# Scalar loop for remaining 0-3 keys
.Lremainder:
    test %r12, %r12
    jz .Ldone

.Lscalar_loop:
    # Load key
    mov (%rcx), %r11
    add $8, %rcx

    # Binary search (scalar)
    xor %r9, %r9          # low = 0
    mov %rdi, %r10        # high = n

.Lscalar_bin:
    cmp %r9, %r10
    jle .Lscalar_done
    mov %r9, %rax
    add %r10, %rax
    shr %rax              # mid = (low + high) / 2
    mov (%rsi,%rax,8), %rdx   # value = sorted[mid]
    cmp %rdx, %r11        # compare key (r11) with value (rdx)
    jg .Lscalar_greater   # if key > value -> low = mid+1
    mov %rax, %r10        # high = mid
    jmp .Lscalar_bin

.Lscalar_greater:
    lea 1(%rax), %r9      # low = mid+1
    jmp .Lscalar_bin

.Lscalar_done:
    mov %r9, (%r8)        # store result (low)
    add $8, %r8

    dec %r12
    jnz .Lscalar_loop

.Ldone:
    pop %r12
    ret

.size lower_bound, .-lower_bound
