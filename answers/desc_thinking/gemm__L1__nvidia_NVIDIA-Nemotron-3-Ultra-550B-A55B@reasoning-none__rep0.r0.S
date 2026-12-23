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
     * %rdi  = ni
     * %rsi  = nj
     * %rdx  = nk
     * %rcx  = alpha (first 8 bytes on stack? No, 5th arg is on stack)
     * %r8   = beta
     * %r9   = C
     * 8(%rsp) = A (after pushes, original stack pointer + 48)
     * 16(%rsp) = B
     * Actually, args 1-6 in registers: rdi, rsi, rdx, rcx, r8, r9.
     * Arg 7 (A) on stack at 8(%rsp) relative to entry? No.
     * Entry stack: return address at 0(%rsp).
     * After 6 pushes (rbp, rbx, r12, r13, r14, r15), stack is aligned to 16 bytes (6*8=48).
     * Arg 7 (A) is at 48(%rsp) relative to current %rsp? Let's calculate.
     * Caller pushes return addr. Stack at entry: [ret].
     * Push 6 regs: [r15][r14][r13][r12][rbx][rbp][ret]. %rsp points to r15.
     * Arg 7 (A) is at 8(%rsp) relative to entry %rsp? No.
     * Standard: Args passed on stack are at positive offsets from %rsp at function entry *before* prologue.
     * At entry: 0(%rsp)=ret, 8(%rsp)=arg7 (A), 16(%rsp)=arg8 (B).
     * After pushing 6 regs (48 bytes), %rsp = entry_rsp - 48.
     * Arg7 (A) is at entry_rsp + 8 = (%rsp + 48) + 8 = 56(%rsp).
     * Arg8 (B) is at entry_rsp + 16 = (%rsp + 48) + 16 = 64(%rsp).
     */
    movq 56(%rsp), %r10   /* %r10 = A */
    movq 64(%rsp), %r11   /* %r11 = B */

    /* Load alpha, beta into XMM registers */
    movsd %xmm0, %xmm5    /* %xmm5 = alpha (passed in xmm0? Wait.) */
    /* SysV AMD64: Integer/pointer args: RDI, RSI, RDX, RCX, R8, R9.
     * FP args: XMM0-XMM7.
     * So alpha is in XMM0, beta in XMM1.
     * C is in R9.
     * ni, nj, nk in RDI, RSI, RDX.
     * A, B on stack.
     */
    movsd %xmm0, %xmm5    /* %xmm5 = alpha */
    movsd %xmm1, %xmm6    /* %xmm6 = beta */

    movq %rdi, %r12       /* %r12 = ni */
    movq %rsi, %r13       /* %r13 = nj */
    movq %rdx, %r14       /* %r14 = nk */
    movq %r9, %r15        /* %r15 = C */

    /* Test for AVX2 support (CPUID) - optional but good practice. 
     * Problem says "You may use SSE2, AVX and AVX2". Assume available.
     * We will use AVX2 (YMM registers, FMA).
     */

    /* Main loop over i (rows of C / A) */
    xorq %rax, %rax       /* i = 0 */
.loop_i:
    cmpq %r12, %rax
    jge .end_i

    /* Scale C[i, :] by beta */
    /* C row start: %r15 + %rax * %r13 * 8 */
    leaq (%r15,%rax,8), %rdi      /* %rdi = base of C row i (wrong, needs * nj) */
    /* Correct: C[i][j] at C + (i * nj + j) * 8 */
    /* Use imul for i * nj */
    movq %rax, %rbx
    imulq %r13, %rbx              /* %rbx = i * nj */
    leaq (%r15,%rbx,8), %rdi      /* %rdi = &C[i][0] */

    /* Vectorized beta scaling */
    movq %r13, %rcx               /* nj */
    shrq $4, %rcx                 /* nj / 4 (YMM = 4 doubles) */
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
    movsd %xmm6, %xmm0            /* beta */
.beta_scalar:
    vmulsd (%rdi), %xmm0, %xmm0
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

    /* Load A[i][k] (scalar) and broadcast */
    /* A[i][k] at A + (i * nk + k) * 8 */
    movq %rax, %rdx               /* i */
    imulq %r14, %rdx              /* i * nk */
    addq %rbx, %rdx               /* i * nk + k */
    vmovsd (%r10,%rdx,8), %xmm0   /* Load A[i][k] */
    vbroadcastsd %xmm0, %ymm1     /* Broadcast to YMM1 */

    /* Inner loop over j (columns of C / B) */
    /* B[k][j] at B + (k * nj + j) * 8 */
    /* C[i][j] at C + (i * nj + j) * 8 */
    movq %rbx, %rdx               /* k */
    imulq %r13, %rdx              /* k * nj */
    leaq (%r11,%rdx,8), %rsi      /* %rsi = &B[k][0] */
    leaq (%r15,%rbx,8), %rdi      /* Wait, %rbx is k. Need i*nj. */
    /* Recompute C row base: %r15 + (i*nj)*8. We have i in %rax. */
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
    /* FMA: C = C + alpha * A_ik * B_kj */
    /* alpha in %xmm5, broadcast to ymm? Or use vmulpd + vfmadd... 
     * vfmadd231pd: dst = dst + src2 * src3.
     * We want C + alpha * Aik * Bkj.
     * Compute T = alpha * Aik (scalar) -> broadcast to YMM.
     * Then C = C + T * Bkj.
     */
    /* Better: Precompute alpha * A[i][k] in scalar, broadcast. */
    /* Let's do it outside j loop. */
    /* %ymm1 = A[i][k]. %xmm5 = alpha. */
    /* vmulsd %xmm5, %xmm1, %xmm1 -> xmm1 = alpha * Aik. vbroadcastsd %xmm1, %ymm1 */
    /* Actually do this once per k. */
    /* Inside loop: vfmadd231pd %ymm2, %ymm1, %ymm3  (ymm3 = ymm3 + ymm1 * ymm2) */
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
    /* alpha * Aik in %xmm1 (lower 64 bits) */
    vmovsd %xmm1, %xmm4         /* xmm4 = alpha * Aik */
.inner_scalar:
    vmovsd (%rsi), %xmm2        /* B[k][j] */
    vmovsd (%rdi), %xmm3        /* C[i][j] */
    vfmadd231sd %xmm2, %xmm4, %xmm3  /* xmm3 = xmm3 + xmm4 * xmm2 */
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
