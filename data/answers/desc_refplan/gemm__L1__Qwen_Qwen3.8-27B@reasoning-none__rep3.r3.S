    .section .text
    .globl gemm
    .type gemm, @function
    .align 16

gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # On entry: rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B
    # xmm0=alpha, xmm1=beta

    # Save alpha and beta to stack
    # rdi, rsi, rdx are used in loops, so save them too
    movq    %rdi, -24(%rsp)
    movq    %rsi, -32(%rsp)
    movq    %rdx, -40(%rsp)
    movsd   %xmm0, -48(%rsp)    # save alpha
    movsd   %xmm1, -56(%rsp)    # save beta

    # rbx = nj & -4
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # r12 = 8 * nj (stride for C and B rows)
    movq    %rsi, %r12
    salq    $3, %r12

    # r13 = 8 * nk (stride for A rows)
    movq    %rdx, %r13
    salq    $3, %r13

.Lrow_loop:
    cmpq    $0, %rdi
    je      .Ldone_rows

    # === Scale current C row by beta ===
    # rcx points to current C row
    # Vector part: process rbx columns in groups of 4
    movq    %rcx, %r14
    movq    %rbx, %r15
    shrq    $2, %r15

    cmpq    $0, %r15
    jle     .Lscale_scalar_start

.Lscale_vec:
    vmovupd 0(%r14), %ymm0
    vmulpd  %xmm1, %ymm0, %ymm0    # Use beta from xmm1? No, xmm1 may be clobbered
    # Actually, let's use the saved beta from stack
    vmovupd 0(%r14), %ymm0
    vmovupd (%r14), %ymm1
    # Hmm, this is getting messy. Let me use a different approach.
    # Load beta once into a ymm register and keep it.

    # Let me broadcast beta to ymm5 at the start.

    # Actually, let me just load from stack each time or broadcast once.
    # Let's broadcast beta to ymm5 before the row loop.

    # I'll restructure: broadcast alpha to ymm4 and beta to ymm5 before row loop.

    # For now, in the scale vec loop:
    vmovupd 0(%r14), %ymm0
    vmovsd  -56(%rsp), %xmm1      # load beta
    vbroadcastsd %xmm1, %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, 0(%r14)
    addq    $32, %r14
    decq    %r15
    jg      .Lscale_vec

.Lscale_scalar_start:
    # Scalar part: process remaining (nj - rbx) columns
    movq    %rsi, %r15
    subq    %rbx, %r15

    cmpq    $0, %r15
    jle     .Lk_loop_start

.Lscale_scalar:
    vmovsd  0(%r14), %xmm0
    vmovsd  -56(%rsp), %xmm1      # load beta
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r14)
    addq    $8, %r14
    decq    %r15
    jg      .Lscale_scalar

.Lk_loop_start:
    # === K loop ===
    xorl    %r11d, %r11d    # k = 0
    movq    %r9, %r10       # r10 = pointer to current row of B

.Lk_loop:
    cmpq    %rdx, %r11
    jge     .Lk_done

    # Compute s = alpha * A[i][k]
    # A[i][k] is at r8 + 8*k
    leaq    (%r8, %r11, 8), %r14
    vmovsd  (%r14), %xmm0
    vmovsd  -48(%rsp), %xmm1      # load alpha
    vmulsd  %xmm1, %xmm0, %xmm0   # xmm0 = alpha * A[i][k]

    # Broadcast to ymm2
    vbroadcastsd %xmm0, %ymm2

    # Vector part: C[i][j..j+3] += s * B[k][j..j+3]
    movq    %rcx, %r14      # r14 = pointer to current C row
    movq    %rbx, %r15
    shrq    $2, %r15

    # r10 should point to B row k: r9 + k * 8 * nj = r9 + r11 * r12
    imulq   %r11, %r12, %rax
    leaq    (%r9, %rax), %r10

    cmpq    $0, %r15
    jle     .Lkvec_scalar_start

.Lkvec:
    vmovupd 0(%r10), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd 0(%r14), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, 0(%r14)
    addq    $32, %r14
    addq    $32, %r10
    decq    %r15
    jg      .Lkvec

.Lkvec_scalar_start:
    # Scalar part for remaining columns
    movq    %rsi, %r15
    subq    %rbx, %r15

    cmpq    $0, %r15
    jle     .Lk_next

.Lkvec_scalar:
    vmovsd  0(%r14), %xmm0        # C[i][j]
    vmovsd  0(%r10), %xmm3        # B[k][j]
    vextractf128 $0, %ymm2, %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5   # xmm5 = s * B[k][j]
    vaddsd  %xmm0, %xmm5, %xmm0   # xmm0 = C[i][j] + s*B[k][j]
    vmovsd  %xmm0, 0(%r14)
    addq    $8, %r14
    addq    $8, %r10
    decq    %r15
    jg      .Lkvec_scalar

.Lk_next:
    incq    %r11
    jmp     .Lk_loop

.Lk_done:
    # Advance to next row
    addq    %r12, %rcx     # C row += 8*nj
    addq    %r13, %r8      # A row += 8*nk
    decq    %rdi
    jmp     .Lrow_loop

.Ldone_rows:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemm, .-gemm
