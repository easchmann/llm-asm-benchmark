    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Save alpha and beta
    subq    $16, %rsp
    movapd  %xmm0, (%rsp)      # save alpha
    movapd  %xmm1, 8(%rsp)     # save beta

    # Load w, x, y, z from stack
    # Original [rsp+8]=w, after 5 pushes (40B) + 16B = 56B, so w at 64(%rsp)
    movq    64(%rsp), %r10     # w
    movq    72(%rsp), %r11     # x
    movq    80(%rsp), %rbx     # y
    movq    88(%rsp), %r12     # z

    # Save n and compute n_aligned
    movq    %rdi, %r15         # r15 = n
    andq    $-4, %rdi
    movq    %rdi, %r14         # r14 = n & ~3

    # Save pointers: A=rsi, u1=rdx, v1=rcx, u2=r8, v2=r9
    # Save these to local variables to avoid clobbering
    movq    %rsi, 96(%rsp)     # save A
    movq    %rdx, 104(%rsp)    # save u1
    movq    %rcx, 112(%rsp)    # save v1
    movq    %r8,  120(%rsp)    # save u2
    movq    %r9,  128(%rsp)    # save v2

    # ============================================================
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    # rax = row i
    xorq    %rax, %rax
s1_row:
    cmpq    %r15, %rax
    jge     s1_done

    # Compute A row base: A + i*n*8
    movq    %rax, %rcx
    imulq   %r15, %rcx
    leaq    (96(%rsp), %rcx, 8), %rcx   # rcx = &A[i*n]

    # Load and broadcast u1[i]
    movsd   (104(%rsp), %rax, 8), %xmm2
    vmovddup %xmm2, %ymm2
    # Load and broadcast u2[i]
    movsd   (120(%rsp), %rax, 8), %xmm3
    vmovddup %xmm3, %ymm3

    # Vector column loop
    xorq    %rdx, %rdx         # rdx = col offset in doubles
s1_col_vec:
    cmpq    %r14, %rdx
    jge     s1_col_tail
    # Load v1[j..j+3]
    vmovupd (112(%rsp), %rdx, 8), %ymm4
    # Load v2[j..j+3]
    vmovupd (128(%rsp), %rdx, 8), %ymm5
    # Load A[i*n+j..j+3]
    vmovupd (%rcx, %rdx, 8), %ymm6
    # ymm6 += ymm2 * ymm4
    vmulpd  %ymm4, %ymm2, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    # ymm6 += ymm3 * ymm5
    vmulpd  %ymm5, %ymm3, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    # Store back
    vmovupd %ymm6, (%rcx, %rdx, 8)
    addq    $4, %rdx
    jmp     s1_col_vec
s1_col_tail:
    # Scalar tail: rdx to r15-1
s1_tail_loop:
    cmpq    %r15, %rdx
    jge     s1_next_row
    # A[i*n+rdx] += u1[i]*v1[rdx] + u2[i]*v2[rdx]
    movsd   (112(%rsp), %rdx, 8), %xmm4
    mulsd   %xmm2, %xmm4
    movsd   (128(%rsp), %rdx, 8), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    addsd   %xmm4, (%rcx, %rdx, 8)
    incq    %rdx
    jmp     s1_tail_loop
s1_next_row:
    incq    %rax
    jmp     s1_row
s1_done:

    # ============================================================
    # Step 2: x[i] += beta * sum_j A[j*n+i] * y[j]
    # i.e., for each column i, x[i] += beta * (A^T * y)[i]
    # Equivalent: for each row j, for each col i: x[i] += beta * y[j] * A[j*n+i]
    # ============================================================
    # rax = row j
    xorq    %rax, %rax
    # Load beta
    movapd  8(%rsp), %xmm0    # xmm0 = beta
s2_row:
    cmpq    %r15, %rax
    jge     s2_done

    # A row j base
    movq    %rax, %rcx
    imulq   %r15, %rcx
    leaq    (96(%rsp), %rcx, 8), %rcx   # rcx = &A[j*n]

    # t = beta * y[j]
    movsd   (%rbx, %rax, 8), %xmm1
    mulsd   %xmm0, %xmm1
    vmovddup %xmm1, %ymm1   # ymm1 = beta * y[j] broadcast

    # Vector col loop
    xorq    %rdx, %rdx
s2_col_vec:
    cmpq    %r14, %rdx
    jge     s2_col_tail
    # Load A[j*n+rdx..rdx+3]
    vmovupd (%rcx, %rdx, 8), %ymm2
    # x[rdx..rdx+3] += ymm1 * ymm2
    vmovupd (%r11, %rdx, 8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r11, %rdx, 8)
    addq    $4, %rdx
    jmp     s2_col_vec
s2_col_tail:
s2_tail_loop:
    cmpq    %r15, %rdx
    jge     s2_next_row
    # x[rdx] += beta * y[j] * A[j*n+rdx]
    movsd   (%rcx, %rdx, 8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, (%r11, %rdx, 8)
    incq    %rdx
    jmp     s2_tail_loop
s2_next_row:
    incq    %rax
    jmp     s2_row
s2_done:

    # ============================================================
    # Step 3: x[i] += z[i]
    # ============================================================
    # Vector
    xorq    %rdx, %rdx
s3_vec:
    cmpq    %r14, %rdx
    jge     s3_tail
    vmovupd (%r11, %rdx, 8), %ymm2
    vmovupd (%r12, %rdx, 8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm2
    vmovupd %ymm2, (%r11, %rdx, 8)
    addq    $4, %rdx
    jmp     s3_vec
s3_tail:
s3_tail_loop:
    cmpq    %r15, %rdx
    jge     s3_done
    addsd   (%r12, %rdx, 8), (%r11, %rdx, 8)
    incq    %rdx
    jmp     s3_tail_loop
s3_done:

    # ============================================================
    # Step 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
    # ============================================================
    # Load alpha
    movapd  (%rsp), %xmm0     # xmm0 = alpha
    # rax = row i
    xorq    %rax, %rax
s4_row:
    cmpq    %r15, %rax
    jge     s4_done

    # A row i base
    movq    %rax, %rcx
    imulq   %r15, %rcx
    leaq    (96(%rsp), %rcx, 8), %rcx   # rcx = &A[i*n]

    # Compute dot product of A row i with x
    xorpd   %xmm2, %xmm2      # accumulator (low 128 bits)
    xorpd   %xmm3, %xmm3      # accumulator (high 128 bits)

    # Vector col loop
    xorq    %rdx, %rdx
s4_col_vec:
    cmpq    %r14, %rdx
    jge     s4_col_tail
    vmovupd (%rcx, %rdx, 8), %ymm4
    vmovupd (%r11, %rdx, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm6
    # Add ymm6 to accumulators
    # ymm6 = [a0,a1,a2,a3], add to xmm2 (low) and xmm3 (high)
    vmovlpd %ymm6, %xmm7
    vaddpd  %xmm7, %xmm2, %xmm2
    vpermilpd $8, %ymm6, %ymm6  # move high to low
    vmovlpd %ymm6, %xmm7
    vaddpd  %xmm7, %xmm3, %xmm3
    addq    $4, %rdx
    jmp     s4_col_vec
s4_col_tail:
s4_tail_loop:
    cmpq    %r15, %rdx
    jge     s4_reduce
    # For tail, accumulate into xmm2 (we'll handle at end)
    movsd   (%rcx, %rdx, 8), %xmm4
    movsd   (%r11, %rdx, 8), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2
    incq    %rdx
    jmp     s4_tail_loop
s4_reduce:
    # Combine xmm2 and xmm3
    addsd   %xmm3, %xmm2
    # w[i] += alpha * dot
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, (%r10, %rax, 8)

    incq    %rax
    jmp     s4_row
s4_done:

    # Epilogue
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size gemver, .-gemver
