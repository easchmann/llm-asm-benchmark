/* gemm.S — double‑precision GEneral Matrix Multiply
 * C := alpha * A * B + beta * C
 * A: ni × nk  (row‑major)
 * B: nk × nj  (row‑major)
 * C: ni × nj  (row‑major, updated in place)
 *
 * System V AMD64 ABI:
 *   rdi = ni, rsi = nj, rdx = nk
 *   xmm0 = alpha, xmm1 = beta
 *   r8  = C, r9 = A
 *   [rsp+8] = B
 *
 * Uses AVX2 (256‑bit YMM, 4×double per vector).
 * No external calls, no AVX‑512.
 */

.section .text
.global gemm
.type   gemm,@function
.align  32

gemm:
    /* ------------------------------------------------------------
     * Prologue: save callee‑saved registers we will clobber.
     * ---------------------------------------------------------- */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp           /* frame pointer (optional, helps debug) */

    /* ------------------------------------------------------------
     * Argument shuffle into named registers.
     * ---------------------------------------------------------- */
    movq    %rdi, %r15           %r15 = ni
    movq    %rsi, %r14           %r14 = nj
    movq    %rdx, %r13           %r13 = nk
    movq    %r8,  %r12           %r12 = C
    movq    %r9,  %r11           %r11 = A
    movq    8(%rsp), %r10        %r10 = B   (first stack slot after return addr)

    /* Broadcast alpha / beta to full YMM */
    vbroadcastsd %xmm0, %ymm0    /* ymm0 = alpha */
    vbroadcastsd %xmm1, %ymm1    /* ymm1 = beta  */

    /* Scratch registers:
     *   rax, rcx, rdx, rsi, rdi, r8‑r11 — free for loops / pointers
     *   ymm2‑ymm15 — accumulators / temporaries
     */

    /* ------------------------------------------------------------
     * Outer loop over i (rows of A / C)
     * ---------------------------------------------------------- */
    xorq    %rax, %rax           /* i = 0 */
.loop_i:
    cmpq    %r15, %rax
    jge     .done_i

    /* Pointers to current row of A and C */
    leaq    (%r11,%rax,8), %rsi          /* rsi = &A[i*lda]  (lda = nk)  */
    leaq    (%r12,%rax,8), %rdi          /* rdi = &C[i*ldc]  (ldc = nj)  */
    /* We'll scale rsi/rdi by nk / nj inside inner loops via indexing. */

    /* --------------------------------------------------------
     * Middle loop over j (columns of B / C) – step 4 (AVX2 width)
     * ------------------------------------------------------ */
    xorq    %rcx, %rcx           /* j = 0 */
.loop_j:
    cmpq    %r14, %rcx
    jge     .next_i

    /* --------------------
     * 4×4 micro‑kernel:
     *   accumulate 4×4 block of C (4 rows × 4 cols) per i‑iteration?
     *   Actually we are inside a single i, so we do 1×4 block per j step.
     *   To expose more ILP we unroll k by 4 and keep 4 accumulators.
     * -------------------- */
    vxorpd  %ymm2, %ymm2, %ymm2      /* acc0 = 0 */
    vxorpd  %ymm3, %ymm3, %ymm3      /* acc1 = 0 */
    vxorpd  %ymm4, %ymm4, %ymm4      /* acc2 = 0 */
    vxorpd  %ymm5, %ymm5, %ymm5      /* acc3 = 0 */

    /* Pointer to B column group (4 consecutive columns) */
    leaq    (%r10,%rcx,8), %r8       /* r8 = &B[0*ldb + j] */
    /* ldb = nj */

    /* --------------------------------------------------------
     * Inner loop over k (depth nk) – unrolled by 4
     * ------------------------------------------------------ */
    xorq    %rdx, %rdx               /* k = 0 */
.loop_k:
    cmpq    %r13, %rdx
    jge     .done_k

    /* Load 4 elements from A[i, k:k+3] (scalar loads, broadcast) */
    vmovsd  (%rsi,%rdx,8), %xmm6          /* A[i, k]   */
    vmovsd  8(%rsi,%rdx,8), %xmm7         /* A[i, k+1] */
    vmovsd  16(%rsi,%rdx,8), %xmm8        /* A[i, k+2] */
    vmovsd  24(%rsi,%rdx,8), %xmm9        /* A[i, k+3] */
    vbroadcastsd %xmm6, %ymm6
    vbroadcastsd %xmm7, %ymm7
    vbroadcastsd %xmm8, %ymm8
    vbroadcastsd %xmm9, %ymm9

    /* Load 4×4 block of B (4 rows × 4 cols) = 4 YMM vectors */
    /* B is row‑major: each row stride = nj */
    vmovupd (%r8,%rdx,8), %ymm10          /* B[k,   j:j+3] */
    leaq    (%r10,%rdx,8), %r9
    addq    %r14, %r9                     /* %r9 = &B[(k+1)*nj + j] */
    vmovupd (%r9), %ymm11                 /* B[k+1, j:j+3] */
    addq    %r14, %r9
    vmovupd (%r9), %ymm12                 /* B[k+2, j:j+3] */
    addq    %r14, %r9
    vmovupd (%r9), %ymm13                 /* B[k+3, j:j+3] */

    /* Rank‑1 updates: acc += A_ik * B_kj */
    vfmadd231pd %ymm10, %ymm6, %ymm2
    vfmadd231pd %ymm11, %ymm7, %ymm2
    vfmadd231pd %ymm12, %ymm8, %ymm2
    vfmadd231pd %ymm13, %ymm9, %ymm2

    /* --------------------------------------------------------
     * We only have one i at a time, so the other three accumulators
     * (ymm3‑ymm5) stay zero.  They are placeholders for a future
     * 4×i unroll.  Keeping them avoids partial‑register stalls.
     * ------------------------------------------------------ */

    addq    $4, %rdx
    jmp     .loop_k
.done_k:

    /* --------------------------------------------------------
     * Remainder k loop (nk % 4)
     * ------------------------------------------------------ */
    cmpq    %r13, %rdx
    jge     .store_block
.rem_k:
    vmovsd  (%rsi,%rdx,8), %xmm6
    vbroadcastsd %xmm6, %ymm6
    vmovupd (%r8,%rdx,8), %ymm10
    vfmadd231pd %ymm10, %ymm6, %ymm2
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .rem_k

.store_block:
    /* C[i, j:j+3] = alpha * acc + beta * C[i, j:j+3] */
    vmovupd (%rdi,%rcx,8), %ymm3          /* load old C */
    vmulpd  %ymm0, %ymm2, %ymm2           /* alpha * acc */
    vmulpd  %ymm1, %ymm3, %ymm3           /* beta  * Cold */
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rcx,8)          /* store */

    /* Advance j by 4 */
    addq    $4, %rcx
    jmp     .loop_j

.next_i:
    incq    %rax
    jmp     .loop_i

.done_i:
    /* ------------------------------------------------------------
     * Epilogue
     * ---------------------------------------------------------- */
    vzeroupper
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
