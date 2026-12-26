.globl gemm
.type gemm, @function

.text
gemm:
    /* Prologue: save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Register assignment (System V AMD64 ABI):
     * Integer/pointer args: RDI, RSI, RDX, RCX, R8, R9.
     * FP args: XMM0-XMM7.
     * arg1 ni   -> %rdi
     * arg2 nj   -> %rsi
     * arg3 nk   -> %rdx
     * arg4 alpha-> %xmm0
     * arg5 beta -> %xmm1
     * arg6 C    -> %r9
     * arg7 A    -> on stack at 8(%rsp) relative to entry
     * arg8 B    -> on stack at 16(%rsp) relative to entry
     *
     * After 6 pushes (48 bytes), stack pointer is entry_rsp - 48.
     * Arg7 (A) at entry_rsp + 8 = (%rsp + 48) + 8 = 56(%rsp)
     * Arg8 (B) at entry_rsp + 16 = (%rsp + 48) + 16 = 64(%rsp)
     */
    movq 56(%rsp), %r10   /* %r10 = A */
    movq 64(%rsp), %r11   /* %r11 = B */

    /* Load alpha, beta into XMM registers */
    movsd %xmm0, %xmm5    /* %xmm5 = alpha */
    movsd %xmm1, %xmm6    /* %xmm6 = beta */

    movq %rdi, %r12       /* %r12 = ni */
    movq %rsi, %r13       /* %r13 = nj */
    movq %rdx, %r14       /* %r14 = nk */
    movq %r9, %r15        /* %r15 = C */

    /* Main loop over i (rows of C / A) */
    xorq %rax, %rax       /* i = 0 */
.loop_i:
    cmpq %r12, %rax
    jge .end_i

    /* Scale C[i, :] by beta */
    /* C row start: C + i * nj * 8 */
    movq %rax, %rbx
    imulq %r13, %rbx              /* %rbx = i * nj */
    leaq (%r15,%rbx,8), %rdi      /* %rdi = &C[i][0] */

    /* Vectorized beta scaling (YMM = 4 doubles) */
    movq %r13, %rcx               /* nj */
    shrq $4, %rcx                 /* nj / 4 */
    testq %rcx, %rcx
    jz .beta_scalar_loop
    vbroadcastsd %xmm6, %ymm0     /* Broadcast beta to YMM0 */
.beta_vec_loop:
    vmulpd (%rdi), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq $32, %rdi
    decq %rcx
    jnz .beta_vec_loop

.beta_scalar_loop:
    /* Remainder handling (nj % 4) */
    movq %r13, %rcx
    andq $3, %rcx
    jz .beta_done
.beta_scalar:
    vmulsd (%rdi), %xmm6, %xmm0
    vmovsd %xmm0, (%rdi)
    addq $8, %rdi
    decq %rcx
    jnz .beta_scalar

.beta_done:

    /* Loop over k */
    xorq %rbx, %rbx               /* k = 0 */
.loop_k:
    cmpq %r14, %rbx
    jge .end_k

    /* Load A[i][k] (scalar), compute alpha * A[i][k], broadcast to YMM */
    /* A[i][k] at A + (i * nk + k) * 8 */
    movq %rax, %rdx               /* i */
    imulq %r14, %rdx              /* i * nk */
    addq %rbx, %rdx               /* i * nk + k */
    vmovsd (%r10,%rdx,8), %xmm0   /* Load A[i][k] */
    vmulsd %xmm5, %xmm0, %xmm0    /* %xmm0 = alpha * A[i][k] */
    vbroadcastsd %xmm0, %ymm1     /* Broadcast to YMM1 */

    /* Inner loop over j (columns of C / B) */
    /* B[k][j] at B + (k * nj + j) * 8 */
    /* C[i][j] at C + (i * nj + j) * 8 */
    movq %rbx, %rdx               /* k */
    imulq %r13, %rdx              /* k * nj */
    leaq (%r11,%rdx,8), %rsi      /* %rsi = &B[k][0] */
    leaq (%r15,%rbx,8), %rdi      /* Wrong base for C, rbx is k. */
    /* Correct C base: %r15 + (i*nj)*8. We have i*nj in %rbx from beta loop? No, %rbx overwritten. */
    /* Recompute i*nj: %rax holds i. */
    movq %rax, %rdx
    imulq %r13, %rdx              /* i * nj */
    leaq (%r15,%rdx,8), %rdi      /* %rdi = &C[i][0] */

    movq %r13, %rcx               /* nj */
    shrq $4, %rcx                 /* nj / 4 */
    testq %rcx, %rcx
    jz .inner_scalar_loop

.inner_vec_loop:
    /* Load B[k][j:j+3] */
    vmovupd (%rsi), %ymm2
    /* Load C[i][j:j+3] */
    vmovupd (%rdi), %ymm3
    /* FMA: C = C + (alpha*Aik) * Bkj */
    /* %ymm1 = alpha*Aik, %ymm2 = Bkj, %ymm3 = C */
    /* vfmadd231pd: dst = dst + src2 * src3. Here dst=%ymm3, src2=%ymm1, src3=%ymm2 */
    vfmadd231pd %ymm2, %ymm1, %ymm3
    vmovupd %ymm3, (%rdi)
    addq $32, %rsi
    addq $32, %rdi
    decq %rcx
    jnz .inner_vec_loop

.inner_scalar_loop:
    movq %r13, %rcx
    andq $3, %rcx
    jz .end_inner
    /* Scalar remainder: C[j] += alpha * Aik * B[k][j] */
    /* alpha * Aik in %xmm0 (lower 64 bits of %ymm1) */
.inner_scalar:
    vmovsd (%rsi), %xmm2        /* B[k][j] */
    vmovsd (%rdi), %xmm3        /* C[i][j] */
    vfmadd231sd %xmm2, %xmm0, %xmm3  /* xmm3 = xmm3 + xmm0 * xmm2 */
    vmovsd %xmm3, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .inner_scalar

.end_inner:
    incq %rbx                   /* k++ */
    jmp .loop_k

.end_k:
    incq %rax                   /* i++ */
    jmp .loop_i

.end_i:
    /* Epilogue */
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemm, .-gemm
