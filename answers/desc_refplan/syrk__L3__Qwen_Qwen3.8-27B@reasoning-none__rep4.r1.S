    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = m, rdx = C, rcx = A
    # xmm0 = alpha, xmm1 = beta

    # Save base pointers
    movq    %rcx, %r12          # r12 = A base
    movq    %rdx, %r13          # r13 = C base

    # rbx = m & ~3
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # Outer loop: i = 0..n-1
    xorl    %r14d, %r14d        # i = 0

.Li_loop:
    cmpq    %rdi, %r14
    jge     .Lend

    # rowC_i = C + i*n*8
    movq    %r14, %r15
    imulq   %rdi, %r15
    shlq    $3, %r15
    leaq    (%r13, %r15), %r9

    # rowA_i = A + i*m*8
    movq    %r14, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15
    leaq    (%r12, %r15), %r8

    # Inner loop: j = 0..i
    xorl    %r11d, %r11d        # j = 0

.Lj_loop:
    cmpq    %r14, %r11
    jg      .Lnext_i

    # rowA_j = A + j*m*8
    movq    %r11, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15
    leaq    (%r12, %r15), %r10

    # Compute dot product of rowA_i (r8) and rowA_j (r10), length m
    # Vector part: k from 0 to rbx (m & ~3), step 4 (32 bytes)

    # Initialize accumulator
    vxorps  %ymm3, %ymm3, %ymm3

    # Vector loop
    movq    %rbx, %r15
    testq   %r15, %r15
    jle     .Lscalar_dot

.Lvec_dot:
    vmovupd (%r8, %r15), %ymm4
    vmovupd (%r10, %r15), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $32, %r15
    cmpq    %rbx, %r15
    jl      .Lvec_dot

.Lscalar_dot:
    # Reduce ymm3 to scalar sum
    # ymm3 = [a, b, c, d]
    # Add upper 128 bits to lower: [a+c, b+d, x, y]
    vextractf128 $1, %ymm3, %xmm5
    movddup   %xmm5, %xmm5
    vaddpd    %xmm5, %ymm3, %ymm3
    # Now ymm3 low 128 = [a+c, b+d]
    # Add the two doubles
    vshufpd   $0x1, %xmm3, %xmm3, %xmm4
    vaddsd    %xmm4, %xmm3, %xmm3

    # Scalar tail: k from rbx to m-1
    movq    %rbx, %r15
    cmpq    %rsi, %r15
    jge     .Ldot_done

.Lscalar_tail:
    vmovsd  (%r8, %r15), %xmm4
    vmovsd  (%r10, %r15), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    addq    $8, %r15
    cmpq    %rsi, %r15
    jl      .Lscalar_tail

.Ldot_done:
    # xmm3 now has the dot product (scalar)
    # C[i][j] = beta * C[i][j] + alpha * dot
    leaq    (%r9, %r11, 8), %r15
    vmovsd  (%r15), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4      # xmm4 = beta * C[i][j]
    vmulsd  %xmm0, %xmm3, %xmm5      # xmm5 = alpha * dot
    vaddsd  %xmm4, %xmm5, %xmm5      # xmm5 = beta*C[i][j] + alpha*dot
    vmovsd  %xmm5, (%r15)

    # Next j
    addq    $1, %r11
    jmp     .Lj_loop

.Lnext_i:
    addq    $1, %r14
    jmp     .Li_loop

.Lend:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk
