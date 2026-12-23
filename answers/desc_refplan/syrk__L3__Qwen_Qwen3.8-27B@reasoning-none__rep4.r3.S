    .text
    .globl syrk
    .type syrk, @function

syrk:
    # Arguments:
    #   rdi = n
    #   rsi = m
    #   rdx = C
    #   rcx = A
    #   xmm0 = alpha
    #   xmm1 = beta

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save base pointers
    movq    %rcx, %r12          # r12 = A base
    movq    %rdx, %r13          # r13 = C base

    # rbx = m & ~3  (largest multiple of 4 <= m)
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # Outer loop: i = 0..n-1
    xorl    %r14d, %r14d        # i = 0

.Li_loop:
    cmpq    %rdi, %r14
    jge     .Lend

    # Compute row offsets
    # rowC_i offset = i * n * 8 bytes
    movq    %r14, %r15
    imulq   %rdi, %r15
    shlq    $3, %r15
    leaq    (%r13, %r15), %r9       # r9 = &C[i][0]

    # rowA_i offset = i * m * 8 bytes
    movq    %r14, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15
    leaq    (%r12, %r15), %r8       # r8 = &A[i][0]

    # Inner loop: j = 0..i
    xorl    %r11d, %r11d        # j = 0

.Lj_loop:
    cmpq    %r14, %r11
    jg      .Lnext_i

    # Compute rowA_j pointer
    # rowA_j offset = j * m * 8 bytes
    movq    %r11, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15
    leaq    (%r12, %r15), %r10    # r10 = &A[j][0]

    # Compute dot product d = sum_k A[i][k] * A[j][k], k=0..m-1
    # Vector part: process 4 doubles at a time up to m & ~3

    # Initialize accumulator
    vxorps  %ymm2, %ymm2, %ymm2

    # Vector loop over k from 0 to rbx (step 4 doubles = 32 bytes)
    movq    %rbx, %r15
    testq   %r15, %r15
    jle     .Lscalar_dot

.Lvec_dot:
    vmovupd (%r8, %r15), %ymm4
    vmovupd (%r10, %r15), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $32, %r15
    cmpq    %rbx, %r15
    jl      .Lvec_dot

.Lscalar_dot:
    # Reduce ymm2 to scalar sum in xmm3
    # ymm2 = [d0, d1, d2, d3]
    # Extract upper 128 bits: xmm5 = [d2, d3]
    vextractf128 $1, %ymm2, %xmm5
    # Lower 128 bits of ymm2: xmm3 = [d0, d1]
    vmovdqa   %xmm2, %xmm3
    # xmm3 = [d0+d2, d1+d3]
    vaddpd    %xmm5, %xmm3, %xmm3
    # Now xmm3 has two doubles: [sum0, sum1]
    # Add them: use vshufpd to swap and add
    vshufpd   $0x1, %xmm3, %xmm3, %xmm4
    vaddsd    %xmm4, %xmm3, %xmm3
    # xmm3 = total vector sum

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
    # xmm3 = dot product
    # C[i][j] = beta * C[i][j] + alpha * dot
    # Address of C[i][j] = r9 + j*8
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
