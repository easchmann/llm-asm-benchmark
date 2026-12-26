    .text
    .globl dot
    .type dot, @function

dot:
    # System V x86-64:
    #   rdi = n
    #   rsi = x
    #   rdx = y
    # Return in xmm0

    # Save n in a local register
    mov     rax, rdi          # rax = n

    # Compute the number of complete groups of 4: n & ~3 (i.e., n - n%4)
    mov     rcx, rax
    and     rcx, -4           # rcx = n & -4 = floor(n/4)*4

    # Save original x and y pointers
    mov     r8, rsi           # r8 = x
    mov     r9, rdx           # r9 = y

    # Clear 256-bit accumulator
    vxorps  ymm0, ymm0, ymm0

    # Number of complete 4-element groups
    mov     r10, rcx
    shr     r10, 2            # r10 = floor(n/4)

    # If there are no complete groups, skip the vector loop
    cmp     r10, 0
    je      .Lscalar_start

.Lvector_loop:
    # Load 4 doubles from x and y, multiply, accumulate
    vmovupd ymm1, [r8]
    vmulpd  ymm1, ymm1, [r9]
    vaddpd  ymm0, ymm0, ymm1

    add     r8, 32            # advance x by 4*8 = 32 bytes
    add     r9, 32            # advance y by 4*8 = 32 bytes
    dec     r10
    jnz     .Lvector_loop

    # Reduce the 4-lane accumulator ymm0 to a single value in xmm0
    # ymm0 has [sum0, sum1, sum2, sum3]
    vextractf128 xmm1, ymm0, 1     # high 128 bits: [sum2, sum3]
    vmovupd  xmm2, ymm0            # low 128 bits: [sum0, sum1]
    vaddpd   xmm2, xmm2, xmm1      # [sum0+sum2, sum1+sum3]
    vshufpd  xmm3, xmm2, xmm2, 1   # [high, high] = [sum1+sum3, sum1+sum3]
    vaddpd   xmm2, xmm2, xmm3      # [sum0+sum2+sum1+sum3, ...]
    vmovsd   xmm0, xmm2            # low double is the total

.Lscalar_start:
    # r8 and r9 point to the start of remaining elements
    # Number of remaining elements = n - (n & -4) = n % 4
    mov     r11, rax          # r11 = n
    sub     r11, rcx          # r11 = n % 4

    # If no remaining elements, done
    test    r11, r11
    jz      .Ldone

.Lscalar_loop:
    vmovsd  xmm1, [r8]
    vmulsd  xmm1, xmm1, [r9]
    vaddsd  xmm0, xmm0, xmm1

    add     r8, 8
    add     r9, 8
    dec     r11
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot
