# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
# double nrm2(long n, const double *x)

    .text
    .globl nrm2
    .p2align 4
nrm2:
    # rdi = n, rsi = x
    # Return in xmm0

    # rax = n & -4 (multiple of 4, the number of elements we can vectorize)
    mov     rax, rdi
    and     rax, -4

    # rcx = i (loop counter)
    xor     rcx, rcx

    # Clear the vector accumulator ymm0
    vpxor   ymm0, ymm0, ymm0

    # Vector loop: process 4 doubles at a time
    # While rcx < rax
    .Lvec_loop:
    cmp     rcx, rax
    jge     .Lvec_done

    # Load 4 doubles: x + 8*rcx
    # rdx = 8 * rcx (byte offset)
    mov     rdx, rcx
    sal     rdx, 3              # rdx = rcx * 8

    # Load ymm1 = x[rcx..rcx+3]
    vmovupd ymm1, [rsi + rdx], ymm1

    # Square each element: ymm1 = ymm1 * ymm1
    vmulpd  ymm1, ymm1, ymm1

    # Add to accumulator: ymm0 += ymm1
    vaddpd  ymm0, ymm0, ymm1

    # Advance rcx by 4
    add     rcx, 4
    jmp     .Lvec_loop

.Lvec_done:
    # Reduce ymm0 (256-bit, 4 doubles) to a single double in xmm0
    # Add upper 128 bits to lower 128 bits
    # ymm0 = [d0, d1, d2, d3] (low to high)
    # We want sum = d0 + d1 + d2 + d3

    # Add the upper 128 bits to the lower 128 bits
    # We need to extract the high 128 bits. Use vextractf128 or vmovhps
    # Let's use vextractf128 into a temporary xmm register, or do it differently.
    # Alternative: use vhaddpd or manual adds.

    # Let me do this more carefully.
    # ymm0 has [s0, s1, s2, s3]
    # I want s0 + s1 + s2 + s3.

    # Method: 
    #   xmm_tmp = high 128 bits of ymm0 = [s2, s3]
    #   xmm_low = low 128 bits of ymm0 = [s0, s1]
    #   xmm_low += xmm_tmp  -> [s0+s2, s1+s3]
    #   then horizontal add: (s0+s2) + (s1+s3)

    # Use vextractf128 to get the high part
    vextractf128 xmm1, ymm0, 1   # xmm1 = [s2, s3]
    vmovlpd    xmm2, ymm0, 0     # Hmm, vextractf128 with imm=0 would give low. Let me just use vextractf128 for both.

    # Actually let me redo this. Let me use two extracts.
    vextractf128 xmm1, ymm0, 0   # xmm1 = [s0, s1]
    vextractf128 xmm2, ymm0, 1   # xmm2 = [s2, s3]

    # Add: xmm1 += xmm2 -> [s0+s2, s1+s3]
    vaddpd     xmm1, xmm1, xmm2

    # Now horizontal add: (s0+s2) + (s1+s3)
    # Use shufpd or extract the second element and add
    # Move [s0+s2, s1+s3], we want to add lane 0 and lane 1
    # Use vshufpd to swap, or just extract
    movhlps    xmm2, xmm1        # xmm2 = [s1+s3, s1+s3]
    vaddsd     xmm1, xmm1, xmm2  # xmm1 = [(s0+s2)+(s1+s3), ...]

    # Move to xmm0
    movsd      xmm0, xmm1

    # Scalar loop: process remaining elements from index rcx to n-1
    # rcx is the current index (number of vector elements processed, which is a multiple of 4)
    # We need to process x[rcx], x[rcx+1], ..., x[n-1]

.Lscalar_loop:
    cmp     rcx, rdi
    jge     .Lscalar_done

    # rdx = 8 * rcx
    mov     rdx, rcx
    sal     rdx, 3

    # Load x[rcx] into xmm1 (scalar)
    movsd   xmm1, [rsi + rdx]

    # Square it
    mulsd   xmm1, xmm1

    # Add to accumulator
    addsd   xmm0, xmm0, xmm1

    # Advance
    inc     rcx
    jmp     .Lscalar_loop

.Lscalar_done:
    # Take square root
    sqrtsd  xmm0, xmm0

    vzeroupper
    ret
