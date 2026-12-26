    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Save n and x
    mov     rax, rdi          # rax = n
    mov     rcx, rsi          # rcx = x pointer

    # Initialize accumulator (ymm0 = 0)
    vxorpd  ymm0, ymm0, ymm0

    # Compute n & -4 for vector loop bound
    mov     rdx, rax
    and     rdx, -4           # rdx = largest multiple of 4 <= n

    # Number of 4-element chunks
    mov     r8, rdx
    shr     r8, 2             # r8 = number of 4-element chunks

    # Vector loop
.Lvec_loop:
    test    r8, r8
    je      .Lvec_done

    # Load 4 doubles from x
    vmovupd ymm1, (rcx)

    # Square each element
    vmulpd  ymm1, ymm1, ymm1

    # Add to accumulator
    vaddpd  ymm0, ymm0, ymm1

    # Advance pointer by 32 bytes
    add     rcx, 32

    # Decrement counter
    dec     r8

    jmp     .Lvec_loop

.Lvec_done:
    # Reduce ymm0: sum all 4 lanes into xmm0
    # xmm0 = lower 128 bits of ymm0
    vmovdqa xmm0, ymm0
    # xmm1 = upper 128 bits of ymm0
    vextractf128 xmm1, ymm0, 1
    # xmm0 = [x0+x2, x1+x3]
    vaddpd  xmm0, xmm0, xmm1

    # Sum the two 64-bit values in xmm0
    # xmm0 = [a, b], want a + b
    # Create [b, a] and add
    vmovdqa xmm1, xmm0
    vshufpd xmm1, xmm1, 0x1   # xmm1 = [b, a]
    vaddpd  xmm0, xmm0, xmm1  # xmm0 = [a+b, b+a], both same

    # Now xmm0 contains the sum of squares from vector part

    # Scalar loop for remaining elements
    mov     r8, rax
    sub     r8, rdx           # r8 = n - (n & -4), 0..3

.Lscalar_loop:
    test    r8, r8
    je      .Lscalar_done

    # Load x[i]
    vmovsd  xmm1, (rcx)
    # Square
    vmulsd  xmm1, xmm1, xmm1
    # Add
    vaddsd  xmm0, xmm0, xmm1

    add     rcx, 8
    dec     r8

    jmp     .Lscalar_loop

.Lscalar_done:
    # Take square root
    vsqrtsd xmm0, xmm0, xmm0

    vzeroupper
    ret

    .size nrm2, .-nrm2
