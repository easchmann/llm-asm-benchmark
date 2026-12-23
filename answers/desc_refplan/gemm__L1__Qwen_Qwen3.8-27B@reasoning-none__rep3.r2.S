    .section .text
    .globl gemm
    .type gemm, @function
    .align 16
gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # On entry: rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B
    # xmm0=alpha, xmm1=beta

    # Save alpha and beta to stack
    movsd   %xmm0, 0(%rsp)    # save alpha
    movsd   %xmm1, 8(%rsp)    # save beta

    # rbx = nj & -4
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # Precompute 8*nj and 8*nk
    # r12 = 8 * nj
    movq    %rsi, %r12
    salq    $3, %r12
    # r13 = 8 * nk
    movq    %rdx, %r13
    salq    $3, %r13

    # Broadcast beta to ymm5
    vmovsd  8(%rsp), %xmm5
    vbroadcastsd %xmm5, %ymm5

    # Row loop: rdi = ni (remaining rows)
    # rcx = pointer to current C row
    # r8  = pointer to current A row
.Lrow_loop:
    cmpq    $0, %rdi
    je      .Ldone_rows

    # === Scale current C row by beta ===
    # Vector part: process rbx columns (in steps of 4)
    movq    %rcx, %r14      # r14 = pointer to current C row
    movq    %rbx, %r15      # r15 = remaining vector columns (count of doubles, not 4-doubles)

    # r15 should be the number of doubles to process in vector part
    # rbx = nj & -4, so rbx is the number of doubles in the vector part
    # Each ymm handles 4 doubles
    # So number of ymm iterations = rbx / 4
    # Let's use r15 as byte offset or just count doubles
    # I'll use r15 as the number of doubles remaining in the vector part

    cmpq    $0, %r15
    jle     .Lscale_scalar_start

.Lscale_vec:
    vmovupd 0(%r14), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, 0(%r14)
    addq    $32, %r14
    subq    $4, %r15
    cmpq    $0, %r15
    jg      .Lscale_vec

.Lscale_scalar_start:
    # Scalar part: process remaining (nj - rbx) columns
    movq    %rsi, %r15
    subq    %rbx, %r15

    cmpq    $0, %r15
    jle     .Lk_loop_start

.Lscale_scalar:
    vmovsd  0(%r14), %xmm0
    vmulsd  8(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r14)
    addq    $8, %r14
    decq    %r15
    cmpq    $0, %r15
    jg      .Lscale_scalar

.Lk_loop_start:
    # === K loop ===
    xorl    %r11d, %r11d    # k = 0
    movq    %r9, %r10       # r10 = pointer to current row of B (B + k*nj*8)

.Lk_loop:
    cmpq    %rdx, %r11
    jge     .Lk_done

    # Compute s = alpha * A[i][k]
    # A[i][k] is at r8 + 8*k
    leaq    (%r8, %r11, 8), %r14
    vmovsd  (%r14), %xmm0
    vmulsd  0(%rsp), %xmm0, %xmm0   # xmm0 = alpha * A[i][k]

    # Broadcast to ymm2
    vbroadcastsd %xmm0, %ymm2

    # Vector part: C[i][j..j+3] += s * B[k][j..j+3]
    movq    %rcx, %r14      # r14 = pointer to current C row
    movq    %rbx, %r15      # r15 = remaining vector columns (number of doubles)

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
    subq    $4, %r15
    cmpq    $0, %r15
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
    # s = alpha * A[i][k] is in the lower 64 bits of ymm2
    # Extract lower double from ymm2 to xmm5
    vextractf128 $0, %ymm2, %xmm5
    # Now xmm5[0:64] = s
    # But vextractf128 gives us the low 128 bits, so xmm5 has s in its low 64 bits
    vmulsd  %xmm3, %xmm5, %xmm5   # xmm5 = s * B[k][j]
    vaddsd  %xmm0, %xmm5, %xmm0   # xmm0 = C[i][j] + s*B[k][j]
    vmovsd  %xmm0, 0(%r14)
    addq    $8, %r14
    addq    $8, %r10
    decq    %r15
    cmpq    $0, %r15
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
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemm, .-gemm
