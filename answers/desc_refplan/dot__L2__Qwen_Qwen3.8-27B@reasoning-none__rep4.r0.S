    .text
    .globl dot
    .type dot, @function

dot:
    # System V x86-64:
    #   rdi = n
    #   rsi = x
    #   rdx = y
    # Return in xmm0

    # Save n in a local register for the scalar remainder
    mov     rax, rdi          # rax = n

    # Compute the number of complete groups of 4: n & ~3 (i.e., n - n%4)
    # n & -4 = n - (n & 3)
    mov     rcx, rax
    and     rcx, -4           # rcx = n & -4 = floor(n/4)*4

    # Vectorized loop: process 4 doubles at a time
    xorps   xmm0, xmm0
    vxorps  ymm0, ymm0, ymm0  # clear 256-bit accumulator
    mov     r8, rsi           # r8 = x
    mov     r9, rdx           # r9 = y

    # We'll use a counter for the vector loop
    # Let's use r10 as the loop counter for vector iterations
    mov     r10, rcx
    shr     r10, 2            # r10 = number of 4-element groups

    # If there are no complete groups, skip the vector loop
    cmp     r10, 0
    je      .Lscalar_start

.Lvector_loop:
    # Load 4 doubles from x and y
    vmovupd ymm1, [r8]
    vmulpd  ymm1, ymm1, [r9]
    vaddpd  ymm0, ymm0, ymm1

    add     r8, 32            # advance x by 4*8 = 32 bytes
    add     r9, 32            # advance y by 4*8 = 32 bytes
    dec     r10
    jnz     .Lvector_loop

    # Reduce the 4-lane accumulator ymm0 to a single value in xmm0
    # ymm0 has [sum0, sum1, sum2, sum3] in 128-bit lanes
    # Add upper 128 bits to lower 128 bits
    # vextractf128 eax, ymm0, 1 ; adds high lane
    vextractf128 xmm1, ymm0, 1
    vmovupd  xmm2, ymm0       # low 128 bits
    vaddpd   xmm2, xmm2, xmm1 # now xmm2 has [sum0+sum2, sum1+sum3]
    # Now add the two elements in xmm2
    # Use shuffle: extract high element and add
    vshufpd  xmm3, xmm2, xmm2, 1  # xmm3 = [high, high]
    vaddpd   xmm2, xmm2, xmm3     # [sum0+sum2 + sum1+sum3, ...]
    vmovsd   xmm0, xmm2           # low double is the total

.Lscalar_start:
    # rsi = x pointer (but we advanced r8), use original rsi + rcx*8
    # Actually, r8 was advanced, so the remaining elements start at r8
    # The number of remaining elements is n - (n & -4) = n % 4
    mov     r11, rax          # r11 = n
    sub     r11, rcx          # r11 = n % 4 (number of remaining elements)

    # r8 points to the start of the remaining elements (already advanced)
    # r9 also points to the start of remaining elements for y

    # But wait: if the vector loop didn't run (r10 == 0 initially), r8 and r9 
    # still point to the original x and y, and rcx = 0, so r11 = n. That's correct.
    # If the vector loop ran, r8 and r9 are advanced by 32 * (n/4) bytes, 
    # which is 8 * (n & -4), so they point to element index (n & -4). Correct.

    # Scalar loop for the remaining r11 elements
    # We need to load from r8 (x) and r9 (y)
    # Use a simple loop
    test    r11, r11
    jz      .Ldone

.Lscalar_loop:
    vmulsd  xmm1, QWORD PTR [r8]
    vmulsd  xmm1, xmm1, QWORD PTR [r9]
    vaddsd  xmm0, xmm0, xmm1

    add     r8, 8
    add     r9, 8
    dec     r11
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot
