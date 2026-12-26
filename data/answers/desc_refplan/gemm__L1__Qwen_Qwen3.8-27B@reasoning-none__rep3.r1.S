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
    pushq   %r16
    pushq   %r17
    pushq   %r10
    pushq   %r11
    pushq   %r13
    pushq   %r14
    # Fix: use proper AVX instructions for 256-bit operations
    # On entry: rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B
    # xmm0=alpha, xmm1=beta

    # rbx = nj & -4
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # Save alpha and beta to stack in case we clobber xmm registers
    # alpha is in xmm0, beta in xmm1
    movsd   %xmm0, (%rsp)    # save alpha
    movsd   %xmm1, 8(%rsp)   # save beta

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
    movq    %rbx, %r15      # r15 = remaining vector columns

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
    movq    %r9, %r10       # r10 = pointer to current row of B (B + k*nj)

.Lk_loop:
    cmpq    %rdx, %r11
    jge     .Lk_done

    # Compute s = alpha * A[i][k]
    # A[i][k] is at r8 + 8*k
    leaq    (%r8, %r11, 8), %r14
    vmovsd  (%r14), %xmm0
    vmulsd  (%rsp), %xmm0, %xmm0   # xmm0 = alpha * A[i][k]

    # Broadcast to ymm2
    vbroadcastsd %xmm0, %ymm2

    # Vector part: C[i][j..j+3] += s * B[k][j..j+3]
    movq    %rcx, %r14      # r14 = pointer to current C row
    movq    %rbx, %r15      # r15 = remaining vector columns
    # r10 currently points to B row k, but we need to advance it
    # Actually r10 should point to start of B row k
    # Let's reset r10 for this k iteration
    leaq    (%r9, %r11, 8), %r10   # This is wrong: should be r9 + k*nj*8
    # Correct: r10 = r9 + k * nj * 8
    leaq    0(%r9), %r10
    imulq   %r12, %r10, %r10      # r10 = k * (8*nj)  -- no, r12 is 8*nj
    # Let's do: r10 = r9 + r11 * r12
    leaq    (%r9, %r11, 8), %r10  # This is still wrong for nj
    # Properly: 
    imulq   %r11, %r12, %r10      # r10 = k * 8 * nj
    addq    %r9, %r10             # r10 = B + k * 8 * nj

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
    vmovsd  0(%r14), %xmm0
    vmovsd  0(%r10), %xmm3
    vmulsd  %xmm3, %xmm0, %xmm0   # This is wrong: we need C + s*B, not C*B
    # Correct:
    vmovsd  0(%r14), %xmm0        # C[i][j]
    vmovsd  0(%r10), %xmm3        # B[k][j]
    vmulsd  (%rsp), %xmm3, %xmm3  # alpha * B[k][j] -- no wait
    # Let me redo:
    # We need: C[i][j] += (alpha * A[i][k]) * B[k][j]
    # xmm0 should hold the product (alpha*A[i][k]) * B[k][j]
    # We have ymm2 = broadcast of alpha*A[i][k], so xmm0 lane 0 has that value
    # But after vmulsd above, xmm0 got clobbered. Let me restructure.
    
    # Actually, let's reload:
    vmovsd  0(%r14), %xmm0        # C[i][j]
    vmovsd  0(%r10), %xmm3        # B[k][j]
    # Get alpha*A[i][k] - it's in the lower lane of ymm2, but let's use a temp
    # Since we broadcasted to ymm2, the lower 64 bits have the value
    vmovsd  %ymm2, %xmm5          # This doesn't work directly
    # Let's just use: the value alpha*A[i][k] is what we computed earlier
    # Store it in a memory location or recompute
    # Simpler: keep track - let's recompute for scalar
    # Actually, let me use a different approach: store s in memory
    
    # Let me restart the scalar part properly
    vmovsd  0(%r14), %xmm0        # C[i][j]
    vmovsd  0(%r10), %xmm3        # B[k][j]
    # We need s = alpha * A[i][k], which is in the lower double of ymm2
    # Extract it:
    vextractpd $0, %ymm2, %xmm5   # xmm5 = alpha * A[i][k]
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
    popq    %r14
    popq    %r13
    popq    %r15
    popq    %r16
    popq    %r17
    popq    %r10
    popq    %r11
    popq    %rbx
    ret

    .size gemm, .-gemm
