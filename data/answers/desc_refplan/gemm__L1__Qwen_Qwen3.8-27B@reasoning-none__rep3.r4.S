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

    # Save alpha and beta to stack (callee-saved xmm not required for these, but we'll save to memory to avoid clobbering)
    # Actually, we can just broadcast them to ymm registers and keep them there.
    # But the plan says to keep xmm0 and xmm1 unchanged. However, we'll use ymm5 for beta and ymm4 for alpha*...
    # Let's save alpha and beta to the stack as planned.
    
    movq    %rdi, -24(%rsp)
    movq    %rsi, -32(%rsp)
    movq    %rdx, -40(%rsp)
    movsd   %xmm0, -48(%rsp)    # save alpha
    movsd   %xmm1, -56(%rsp)    # save beta

    # rbx = nj & -4 (number of columns that can be processed with 256-bit vectors)
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # r12 = 8 * nj (stride for C and B rows)
    movq    %rsi, %r12
    salq    $3, %r12

    # r13 = 8 * nk (stride for A rows)
    movq    %rdx, %r13
    salq    $3, %r13

    # Broadcast beta to ymm5 (for scaling C by beta)
    movsd   -56(%rsp), %xmm1
    vbroadcastsd %xmm1, %ymm5

.Lrow_loop:
    cmpq    $0, %rdi
    je      .Ldone_rows

    # === Scale current C row by beta ===
    # rcx points to current C row
    # Vector part: process rbx/4 groups of 4 doubles
    movq    %rcx, %r14
    movq    %rbx, %r15
    shrq    $2, %r15

    cmpq    $0, %r15
    jle     .Lscale_scalar_start

.Lscale_vec:
    vmovupd 0(%r14), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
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
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r14)
    addq    $8, %r14
    decq    %r15
    jg      .Lscale_scalar

.Lk_loop_start:
    # === K loop ===
    xorl    %r11d, %r11d    # k = 0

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
    # r14 = pointer to current C row
    movq    %rcx, %r14
    movq    %rbx, %r15
    shrq    $2, %r15

    # r10 = pointer to B row k: B + k * 8 * nj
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
    vmovsd  -48(%rsp), %xmm5      # load alpha... wait, we already computed s
    # Actually, we have s in ymm2, so use vextractf128 to get the low 64-bit
    vextractf128 $0, %ymm2, %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4   # xmm4 = s * B[k][j]
    vaddsd  %xmm0, %xmm4, %xmm0   # xmm0 = C[i][j] + s*B[k][j]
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
