    .text
    .globl syrk
    .type  syrk, @function

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = m
    # rdx = C, rcx = A, xmm0 = alpha, xmm1 = beta

    movq    %r13, %rbx
    andq    $-4, %rbx       # rbx = m & ~3

    vmovsd  %xmm0, %xmm6    # xmm6 = alpha
    vmovsd  %xmm1, %xmm7    # xmm7 = beta

    xorl    %r8d, %r8d      # i = 0

.Louter:
    # r8 = i
    movq    %r12, %rax
    imulq   %r8, %rax
    leaq    (%rdx, %rax, 8), %r9   # r9 = &C[i][0]

    movq    %r13, %rax
    imulq   %r8, %rax
    leaq    (%rcx, %rax, 8), %r10  # r10 = &A[i][0]

    xorl    %r11d, %r11d    # j = 0

.Linner:
    # r11 = j, r8 = i, r9 = &C[i][0], r10 = &A[i][0]
    movq    %r11, %rax
    imulq   %r13, %rax
    leaq    (%rcx, %rax, 8), %r14  # r14 = &A[j][0]

    # Compute dot = sum_k A[i][k] * A[j][k]
    # r10 = &A[i][0], r14 = &A[j][0]
    vpxor   %ymm2, %ymm2, %ymm2
    vxorps  %xmm3, %xmm3, %xmm3

    movq    %rbx, %rax      # rax = m & ~3
    shrq    $2, %rax         # rax = (m&~3) / 4

.Lvec_loop:
    testq   %rax, %rax
    je      .Lvec_done
    vmovupd (%r10), %ymm0
    vmovupd (%r14), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $32, %r10
    addq    $32, %r14
    decq    %rax
    jmp     .Lvec_loop

.Lvec_done:
    # Scalar tail
    movq    %r13, %rax
    subq    %rbx, %rax      # rax = m - (m&~3)

.Lscalar_loop:
    testq   %rax, %rax
    je      .Lreduce
    vmovsd  (%r10), %xmm0
    vmovsd  (%r14), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm3, %xmm3
    addq    $8, %r10
    addq    $8, %r14
    decq    %rax
    jmp     .Lscalar_loop

.Lreduce:
    # Reduce ymm2 (4 doubles) + xmm3 (scalar) into xmm2
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    # xmm2 now has 4 lanes: [d0, d1, d2, d3] where d0,d1 are from low, d2,d3 from high
    # Actually vaddpd added the two 128-bit halves, so xmm2 has [lo0+hi0, lo1+hi1, lo2+hi2, lo3+hi3]?
    # Wait, ymm2 had 4 doubles. After extract high 128 bits into xmm0, 
    # xmm2 (low) has doubles 0,1 and xmm0 (high) has doubles 2,3.
    # vaddpd adds corresponding elements: result has [d0+d2, d1+d3, ?, ?]
    # But we only care about the first 2 doubles in the result for the next step?
    # Actually, we want the sum of all 4.
    # After vaddpd, xmm2[0] = d0+d2, xmm2[1] = d1+d3, xmm2[2], xmm2[3] are also computed but we ignore them?
    # No, vaddpd operates on the full 128 bits. 
    # Let's use a different reduction.
    # Better: 
    # vextractf128 $1, %ymm2, %xmm0  -> xmm0 = high 2 doubles
    # vaddpd %xmm0, %ymm2, %ymm2     -> ymm2 low 128 bits = d0+d2, d1+d3
    # Now we have a 128-bit value with 2 doubles we care about: [sum0, sum1, sum2, sum3] but actually just [d0+d2, d1+d3] in the low 64*2 bits.
    # We can use vmovlhps to get the lower 64 bits? No, we need to add the two 64-bit halves.
    # Let's use vpermilps or just add the two scalars.
    # Actually, simpler:
    # vextractf128 $1, %ymm2, %xmm0
    # vaddpd %xmm0, %xmm2, %xmm2  # xmm2 now has [d0+d2, d1+d3, d0+d2, d1+d3]? No, just the first two are valid.
    # Then vmovhlps %xmm2, %xmm0, %xmm0 # get the second double (d1+d3)
    # vaddsd %xmm0, %xmm2, %xmm2       # add the two partial sums
    # Let's redo the reduction properly.

    # Redo reduction:
    vextractf128 $1, %ymm2, %xmm0   # xmm0 = high 2 doubles (d2, d3)
    vaddpd  %xmm0, %xmm2, %xmm2     # xmm2 low 128 bits = (d0+d2, d1+d3, ...)
    vmovhlps %xmm2, %xmm0, %xmm0    # xmm0 = d1+d3 (the second double of the result)
    vaddsd  %xmm0, %xmm2, %xmm2     # xmm2 = (d0+d2) + (d1+d3) = total sum
    vaddsd  %xmm3, %xmm2, %xmm2     # add scalar tail, xmm2 = total dot product

    # C[i][j] = beta * C[i][j] + alpha * dot
    # C[i][j] is at r9 + j*8
    movq    %r11, %rax
    leaq    (%r9, %rax, 8), %rax  # rax = &C[i][j]
    vmovsd  (%rax), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0   # beta * C[i][j]
    vmulsd  %xmm6, %xmm2, %xmm2   # alpha * dot
    vaddsd  %xmm0, %xmm2, %xmm2   # result
    vmovsd  %xmm2, (%rax)

    # j++
    addl    $1, %r11d
    cmpl    %r8d, %r11d
    jle     .Linner

    # i++
    addl    $1, %r8d
    cmpl    %r12d, %r8d
    jl      .Louter

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size syrk, .-syrk
