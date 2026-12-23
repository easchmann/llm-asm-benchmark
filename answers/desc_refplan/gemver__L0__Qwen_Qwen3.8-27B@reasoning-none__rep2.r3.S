    .text
    .globl gemver
    .type gemver, @function
gemver:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Now rsp has 7 pushes = 56 bytes
    # Original arguments on stack: [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z
    # With 7 pushes, these are at rsp+8+56=64, 72, 80, 88
    movq    64(%rsp), %r10     # w
    movq    72(%rsp), %r11     # x
    movq    80(%rsp), %rbx     # y
    movq    88(%rsp), %r12     # z

    # n is in rdi
    movq    %rdi, %r15         # r15 = n
    andq    $-4, %rdi
    movq    %rdi, %r14         # r14 = n & ~3

    # A=rsi, u1=rdx, v1=rcx, u2=r8, v2=r9
    # alpha in xmm0, beta in xmm1
    # Save alpha and beta to stack
    movsd   %xmm0, 96(%rsp)    # save alpha
    movsd   %xmm1, 104(%rsp)   # save beta

    # ============================================================
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    xorq    %rax, %rax
.L1:
    cmpq    %r15, %rax
    jge     .L1_end

    # Compute A row base: A + i*n*8
    leaq    (%rsi,%rax,8), %rcx
    movq    %rax, %r8
    imulq   %r15, %r8
    leaq    (%rsi,%r8,8), %rcx   # rcx = &A[i*n]

    # Load and broadcast u1[i]
    movsd   (%rdx,%rax,8), %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2
    vshufpd   $0x00, %ymm2, %ymm2, %ymm2

    # Load and broadcast u2[i]
    movsd   (%r8,%rax,8), %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3
    vshufpd   $0x00, %ymm3, %ymm3, %ymm3

    # Vector column loop
    xorq    %rdx, %rdx
.L2:
    cmpq    %r14, %rdx
    jge     .L2_end

    # Load v1[j..j+3]
    vmovupd (%rcx,%rdx,8), %ymm4
    # Load v2[j..j+3]
    vmovupd (%r8,%rdx,8), %ymm5
    # Load A[i*n+j..j+3]
    vmovupd (%rcx,%rdx,8), %ymm6

    # ymm6 += ymm2 * ymm4
    vmulpd  %ymm4, %ymm2, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6

    # ymm6 += ymm3 * ymm5
    vmulpd  %ymm5, %ymm3, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6

    # Store back
    vmovupd %ymm6, (%rcx,%rdx,8)

    addq    $4, %rdx
    jmp     .L2
.L2_end:
    # Scalar tail: rdx to r15-1
.L3:
    cmpq    %r15, %rdx
    jge     .L3_end

    # A[i*n+rdx] += u1[i]*v1[rdx] + u2[i]*v2[rdx]
    movsd   (%rcx,%rdx,8), %xmm4
    mulsd   %xmm2, %xmm4
    movsd   (%r8,%rdx,8), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    addsd   %xmm4, (%rcx,%rdx,8)

    incq    %rdx
    jmp     .L3
.L3_end:
    incq    %rax
    jmp     .L1
.L1_end:

    # ============================================================
    # Step 2: x[i] += beta * sum_j A[j*n+i] * y[j]
    # ============================================================
    xorq    %rax, %rax
.L4:
    cmpq    %r15, %rax
    jge     .L4_end

    # A row j base
    leaq    0(,%rax,8), %rcx
    movq    %rax, %r8
    imulq   %r15, %r8
    leaq    (%rsi,%r8,8), %rcx   # rcx = &A[j*n]

    # t = beta * y[j]
    movsd   (%rbx,%rax,8), %xmm1
    movsd   104(%rsp), %xmm0     # load beta
    mulsd   %xmm0, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1
    vshufpd   $0x00, %ymm1, %ymm1, %ymm1   # ymm1 = beta * y[j] broadcast

    # Vector col loop
    xorq    %rdx, %rdx
.L5:
    cmpq    %r14, %rdx
    jge     .L5_end

    # Load A[j*n+rdx..rdx+3]
    vmovupd (%rcx,%rdx,8), %ymm2
    # x[rdx..rdx+3] += ymm1 * ymm2
    vmovupd (%r11,%rdx,8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rdx,8)

    addq    $4, %rdx
    jmp     .L5
.L5_end:
    # Scalar tail
.L6:
    cmpq    %r15, %rdx
    jge     .L6_end

    # x[rdx] += beta * y[j] * A[j*n+rdx]
    movsd   (%rcx,%rdx,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, (%r11,%rdx,8)

    incq    %rdx
    jmp     .L6
.L6_end:
    incq    %rax
    jmp     .L4
.L4_end:

    # ============================================================
    # Step 3: x[i] += z[i]
    # ============================================================
    xorq    %rdx, %rdx
.L7:
    cmpq    %r14, %rdx
    jge     .L7_end

    vmovupd (%r11,%rdx,8), %ymm2
    vmovupd (%r12,%rdx,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm2
    vmovupd %ymm2, (%r11,%rdx,8)

    addq    $4, %rdx
    jmp     .L7
.L7_end:
    # Scalar tail
.L8:
    cmpq    %r15, %rdx
    jge     .L8_end

    addsd   (%r12,%rdx,8), (%r11,%rdx,8)

    incq    %rdx
    jmp     .L8
.L8_end:

    # ============================================================
    # Step 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
    # ============================================================
    xorq    %rax, %rax
.L9:
    cmpq    %r15, %rax
    jge     .L9_end

    # A row i base
    leaq    0(,%rax,8), %rcx
    movq    %rax, %r8
    imulq   %r15, %r8
    leaq    (%rsi,%r8,8), %rcx   # rcx = &A[i*n]

    # Compute dot product of A row i with x
    xorpd   %xmm2, %xmm2      # accumulator (low 128 bits)
    xorpd   %xmm3, %xmm3      # accumulator (high 128 bits)

    # Vector col loop
    xorq    %rdx, %rdx
.L10:
    cmpq    %r14, %rdx
    jge     .L10_end

    vmovupd (%rcx,%rdx,8), %ymm4
    vmovupd (%r11,%rdx,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm6

    # Add ymm6 to accumulators
    # ymm6 = [a0,a1,a2,a3], add to xmm2 (low) and xmm3 (high)
    vmovapd %ymm6, %xmm7
    vaddpd  %xmm7, %xmm2, %xmm2

    vpermilpd $8, %ymm6, %ymm6  # move high to low
    vmovapd %ymm6, %xmm7
    vaddpd  %xmm7, %xmm3, %xmm3

    addq    $4, %rdx
    jmp     .L10
.L10_end:
    # Scalar tail
.L11:
    cmpq    %r15, %rdx
    jge     .L11_end

    # For tail, accumulate into xmm2 (we'll handle at end)
    movsd   (%rcx,%rdx,8), %xmm4
    movsd   (%r11,%rdx,8), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2

    incq    %rdx
    jmp     .L11
.L11_end:

    # Combine xmm2 and xmm3
    addsd   %xmm3, %xmm2
    # w[i] += alpha * dot
    movsd   96(%rsp), %xmm0     # load alpha
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, (%r10,%rax,8)

    incq    %rax
    jmp     .L9
.L9_end:

    # Epilogue
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size gemver, .-gemver
