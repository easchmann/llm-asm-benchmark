    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    # Return in xmm0

    # Clear the accumulator
    vpxor   ymm0, ymm0, ymm0

    # Compute the vector loop bound: n & -4
    mov     rax, rdi          # rax = n
    and     rcx, rax, -4      # rcx = n & -4

    mov     r8, $0            # r8 = 0 (element index)

    test    rcx, rcx
    je      .Lskip_vec

.Lvec_loop:
    # Load 4 doubles from x and y, multiply, accumulate
    vmovupd ymm1, (rsi, r8, 8)
    vmovupd ymm2, (rdx, r8, 8)
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1

    add     r8, $4
    cmp     r8, rcx
    jl      .Lvec_loop

    # Reduce the four lanes of ymm0 into xmm0
    # ymm0 = [d3, d2, d1, d0]
    vextractf128 xmm1, ymm0, 0   # xmm1 = [d1, d0]
    vextractf128 xmm2, ymm0, 1   # xmm2 = [d3, d2]
    vaddpd   xmm1, xmm1, xmm2    # xmm1 = [d3+d1, d2+d0]

    # Sum the two doubles in xmm1
    # vshufpd $9, xmm1, xmm1, xmm3 gives xmm3 = [elem1, elem0]
    vshufpd  $9, xmm1, xmm1, xmm3
    vaddpd   xmm0, xmm1, xmm3
    # xmm0 low = (d3+d1) + (d2+d0) = d0+d1+d2+d3

.Lskip_vec:
    # Now handle the remaining scalar elements
    # r8 contains the number of elements already processed (multiple of 4)
    # rax = n
    cmp     r8, rax
    jge     .Ldone

.Lscalar_loop:
    vmulsd  xmm4, (rsi, r8, 8), (rdx, r8, 8)
    vaddsd  xmm0, xmm0, xmm4
    inc     r8
    cmp     r8, rax
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
