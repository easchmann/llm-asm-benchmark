    .text
    .globl syrk
    .type  syrk, @function

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi=n, rsi=m, rdx=C, rcx=A, xmm0=alpha, xmm1=beta
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = m
    movq    %rdx, %r14      # r14 = C
    movq    %rcx, %r15      # r15 = A
    vmovsd  %xmm0, %xmm6    # xmm6 = alpha
    vmovsd  %xmm1, %xmm7    # xmm7 = beta

    movq    %r13, %rbx
    andq    $-4, %rbx       # rbx = m & ~3

    xorl    %r8d, %r8d      # i = 0

.Louter:
    # r8 = i
    movq    %r12, %rax
    imulq   %r8, %rax
    leaq    (%r14, %rax, 8), %r9   # r9 = &C[i][0]

    movq    %r13, %rax
    imulq   %r8, %rax
    leaq    (%r15, %rax, 8), %r10  # r10 = &A[i][0]

    xorl    %r11d, %r11d    # j = 0

.Linner:
    # r11 = j, r8 = i, r9 = &C[i][0], r10 = &A[i][0]
    movq    %r11, %rax
    imulq   %r13, %rax
    leaq    (%r15, %rax, 8), %r12  # r12 = &A[j][0]

    # Compute dot = sum_k A[i][k] * A[j][k]
    # r10 = &A[i][0], r12 = &A[j][0]
    vpxor   %ymm2, %ymm2, %ymm2
    vxorps  %xmm5, %xmm5, %xmm5

    # Use r13 as temp for A[i] ptr, r14 as temp for A[j] ptr? No, r14 = C.
    # Let me use r13 and r14 carefully. Actually, let me just use rax for loop count
    # and keep r10, r12 as pointers.

    movq    %rbx, %rax      # rax = number of vector iterations (m/4, but using m&~3 means rax = m&~3, step 4)
                            # Actually we want to iterate while rax > 0, subtracting 4 each time
                            # rax = m & ~3, so number of elements is rax, number of 4-element steps = rax/4
    shrq    $2, %rax         # rax = (m&~3) / 4

.Lvec_loop:
    testq   %rax, %rax
    je      .Lvec_done
    vmovupd (%r10), %ymm0
    vmovupd (%r12), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $32, %r10
    addq    $32, %r12
    decq    %rax
    jmp     .Lvec_loop

.Lvec_done:
    # r10 and r12 have advanced past the vector part
    # Scalar tail: m - (m&~3) elements
    movq    %r13, %rax
    subq    %rbx, %rax      # rax = scalar tail count

.Lscalar_loop:
    testq   %rax, %rax
    je      .Lreduce
    vmovsd  (%r10), %xmm0
    vmovsd  (%r12), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5
    addq    $8, %r10
    addq    $8, %r12
    decq    %rax
    jmp     .Lscalar_loop

.Lreduce:
    # Reduce ymm2 (4 doubles) + xmm5 (scalar) into a single double
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2   # xmm2 = [sum0+sum2, sum1+sum3]
    vmovlhps %xmm2, %xmm2, %xmm3  # xmm3 = [sum0+sum2, sum0+sum2]
    vaddsd  %xmm3, %xmm2, %xmm2   # xmm2 = sum0+sum2+sum1+sum3
    vaddsd  %xmm5, %xmm2, %xmm2   # xmm2 = total dot product

    # C[i][j] = beta * C[i][j] + alpha * dot
    # r9 = &C[i][0], j is in... we lost j. 
    # Wait, r11 was j, but I didn't overwrite it. Let me check: r11 is still j.
    # Yes, r11 = j.
    leaq    (%r9, %r11, 8), %rax
    vmovsd  (%rax), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0   # beta * C[i][j]
    vmulsd  %xmm6, %xmm2, %xmm2   # alpha * dot
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)

    # Next j
    incq    %r11
    cmpq    %r8, %r11
    jle     .Linner

    # Next i
    incq    %r8
    cmpq    %r12, %r8
    jl      .Louter

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret
