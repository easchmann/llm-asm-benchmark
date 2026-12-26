    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B
    # xmm0 = alpha, xmm1 = beta

    # Save sizes
    movq    %rsi, %r14
    shlq    $3, %r14            # r14 = 8 * nj (stride for C and B rows)
    movq    %rdx, %r15
    shlq    $3, %r15            # r15 = 8 * nk (stride for A rows)

    # r13 = nj & -4
    movq    %rsi, %r13
    andq    $-4, %r13

    # Outer loop counter
    movq    %rdi, %rbx          # rbx = ni (row counter)

.row_outer:
    # rcx points to current C row, r8 points to current A row

    # (a) Scale C row by beta
    xorl    %eax, %eax          # j = 0
.scale_vec:
    cmpq    %r13, %rax
    jge     .scale_vec_done
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .scale_vec
.scale_vec_done:
    movq    %r13, %rax          # j starts at r13
.scale_scalar:
    cmpq    %rsi, %rax
    jge     .k_loop
    movsd   (%rcx,%rax,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%rcx,%rax,8)
    addq    $1, %rax
    jmp     .scale_scalar

.k_loop:
    xorl    %r11d, %r11d        # k = 0
    movq    %r9, %r10           # r10 = B row pointer

.k_inner:
    cmpq    %rdx, %r11
    jge     .next_row

    # s = alpha * A[i][k]
    # Load A[i][k] = *(r8 + 8*k)
    # Compute s = alpha * A[i][k], broadcast to ymm2
    movsd   (%r8,%r11,8), %xmm3
    mulsd   %xmm0, %xmm3        # xmm3 = alpha * A[i][k]
    vinsertf128 $0x1, %xmm3, %ymm3, %ymm3
    vmovddup %ymm3, %ymm2       # ymm2 = [s, s, s, s]

    # Vector part: j < r13, step 4
    xorl    %eax, %eax
.k_vec:
    cmpq    %r13, %rax
    jge     .k_vec_done
    # C[j..j+3] += ymm2 * B_row[j..j+3]
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  (%rcx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .k_vec
.k_vec_done:
    # Scalar part
    movq    %r13, %rax
.k_scalar:
    cmpq    %rsi, %rax
    jge     .k_next
    # s = alpha * A[i][k] is in xmm3
    # But we need to reload it because ymm3 was reused
    # Actually, let's compute s fresh for scalar part
    movsd   (%r8,%r11,8), %xmm4
    mulsd   %xmm0, %xmm4        # xmm4 = alpha * A[i][k]
    # Now C[i][j] += s * B[k][j]
    movsd   (%r10,%rax,8), %xmm5
    mulsd   %xmm4, %xmm5
    movsd   (%rcx,%rax,8), %xmm4
    addsd   %xmm5, %xmm4
    movsd   %xmm4, (%rcx,%rax,8)
    addq    $1, %rax
    jmp     .k_scalar

.k_next:
    addq    %r14, %r10          # advance B row by 8*nj
    addq    $1, %r11
    jmp     .k_inner

.next_row:
    addq    %r14, %rcx          # next C row
    addq    %r15, %r8           # next A row
    decq    %rbx
    jnz     .row_outer

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
