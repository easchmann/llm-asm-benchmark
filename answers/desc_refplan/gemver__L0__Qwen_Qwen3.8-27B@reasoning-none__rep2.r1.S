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
    # We need to save alpha and beta somewhere safe.
    # Let's save them in xmm registers that we won't clobber until we need them.
    # Actually, we can just keep them in xmm0 and xmm1, but we need to be careful.
    # Let's use memory to save them since we'll use xmm0/xmm1 for other things.
    # But we can also just use them directly and reload if needed.
    # Let's save to stack: sub $32, %rsp; but we already have our frame.
    # Let's just use the existing space. We have 64-89 used.
    # Let's use 96(%rsp) and 104(%rsp) for alpha and beta.
    movsd   %xmm0, 96(%rsp)    # save alpha
    movsd   %xmm1, 104(%rsp)   # save beta

    # ============================================================
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    xorq    %rax, %rax
1:
    cmpq    %r15, %rax
    jge     1b

    # Compute A row base: A + i*n*8
    leaq    0(,%rax,8), %rcx
    movq    %rax, %r8
    imulq   %r15, %r8
    leaq    (%rsi,%r8,8), %rcx   # rcx = &A[i*n]

    # Load and broadcast u1[i]
    movsd   (%rdx,%rax,8), %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2  # broadcast to 256-bit
    vshufpd   $0x00, %ymm2, %ymm2, %ymm2 # ensure all lanes have the same value

    # Load and broadcast u2[i]
    movsd   (%r8,%rax,8), %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3
    vshufpd   $0x00, %ymm3, %ymm3, %ymm3

    # Vector column loop
    xorq    %rdx, %rdx
2:
    cmpq    %r14, %rdx
    jge     2b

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
    jmp     2b
3:
    # Scalar tail: rdx to r15-1
4:
    cmpq    %r15, %rdx
    jge     4b

    # A[i*n+rdx] += u1[i]*v1[rdx] + u2[i]*v2[rdx]
    movsd   (%rcx,%rdx,8), %xmm4
    mulsd   %xmm2, %xmm4
    movsd   (%r8,%rdx,8), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    addsd   %xmm4, (%rcx,%rdx,8)

    incq    %rdx
    jmp     4b
5:
    incq    %rax
    jmp     1b

    # ============================================================
    # Step 2: x[i] += beta * sum_j A[j*n+i] * y[j]
    # ============================================================
    xorq    %rax, %rax
6:
    cmpq    %r15, %rax
    jge     6b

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
7:
    cmpq    %r14, %rdx
    jge     7b

    # Load A[j*n+rdx..rdx+3]
    vmovupd (%rcx,%rdx,8), %ymm2
    # x[rdx..rdx+3] += ymm1 * ymm2
    vmovupd (%r11,%rdx,8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rdx,8)

    addq    $4, %rdx
    jmp     7b
8:
8:
    cmpq    %r15, %rdx
    jge     8b

    # x[rdx] += beta * y[j] * A[j*n+rdx]
    movsd   (%rcx,%rdx,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, (%r11,%rdx,8)

    incq    %rdx
    jmp     8b
9:
    incq    %rax
    jmp     6b

    # ============================================================
    # Step 3: x[i] += z[i]
    # ============================================================
    xorq    %rdx, %rdx
10:
    cmpq    %r14, %rdx
    jge     10b

    vmovupd (%r11,%rdx,8), %ymm2
    vmovupd (%r12,%rdx,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm2
    vmovupd %ymm2, (%r11,%rdx,8)

    addq    $4, %rdx
    jmp     10b
11:
11:
    cmpq    %r15, %rdx
    jge     11b

    addsd   (%r12,%rdx,8), (%r11,%rdx,8)

    incq    %rdx
    jmp     11b
12:

    # ============================================================
    # Step 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
    # ============================================================
    xorq    %rax, %rax
13:
    cmpq    %r15, %rax
    jge     13b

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
14:
    cmpq    %r14, %rdx
    jge     14b

    vmovupd (%rcx,%rdx,8), %ymm4
    vmovupd (%r11,%rdx,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm6

    # Add ymm6 to accumulators
    # ymm6 = [a0,a1,a2,a3], add to xmm2 (low) and xmm3 (high)
    vmovlpd %ymm6, %xmm7
    vaddpd  %xmm7, %xmm2, %xmm2

    vpermilpd $8, %ymm6, %ymm6  # move high to low
    vmovlpd %ymm6, %xmm7
    vaddpd  %xmm7, %xmm3, %xmm3

    addq    $4, %rdx
    jmp     14b
15:
15:
    cmpq    %r15, %rdx
    jge     15b

    # For tail, accumulate into xmm2 (we'll handle at end)
    movsd   (%rcx,%rdx,8), %xmm4
    movsd   (%r11,%rdx,8), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2

    incq    %rdx
    jmp     15b
16:

    # Combine xmm2 and xmm3
    addsd   %xmm3, %xmm2
    # w[i] += alpha * dot
    movsd   96(%rsp), %xmm0     # load alpha
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, (%r10,%rax,8)

    incq    %rax
    jmp     13b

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
