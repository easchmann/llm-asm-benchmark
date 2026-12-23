/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 calling convention (register allocation is PER CLASS):
 *   n  (long)   -> %rdi        first INTEGER-class argument
 *   a  (double) -> %xmm0       first SSE-class argument
 *   x  (double*)-> %rsi        second INTEGER-class argument  <-- NOT %rdx
 *
 * Computes x[i] = a * x[i] for 0 <= i < n, in place (n >= 1; n <= 0 is a no-op).
 *
 * Strategy:
 *   - broadcast 'a' into all four lanes of %ymm1,
 *   - main loop: 16 doubles (4 YMM vectors) per iteration,
 *   - secondary loop: 4 doubles (1 YMM vector) per iteration,
 *   - scalar tail: 0..3 elements.
 * All loads/stores are VEX-encoded unaligned moves, so x may have any
 * alignment.  No callee-saved register is disturbed, no stack frame is used,
 * no external function is called.  Only SSE2/AVX/AVX2 (no AVX-512); the
 * broadcast is done with AVX instructions only (vmovddup + vinsertf128).
 */

        .text
        .p2align 4
        .globl  scal
        .type   scal, @function
scal:
        testq   %rdi, %rdi              /* n <= 0 -> nothing to do */
        jle     .Lexit

        /* %ymm1 = a a a a */
        vmovddup    %xmm0, %xmm1                    /* xmm1 = a a        */
        vinsertf128 $1, %xmm1, %ymm1, %ymm1         /* ymm1 = a a a a    */

        movq    %rdi, %rcx              /* %rcx = remaining elements */
        movq    %rsi, %rdx              /* working pointer = x       */

        /* ---- main loop: 16 doubles (128 bytes) per iteration ---------- */
        cmpq    $16, %rcx
        jl      .Lrest4

        .p2align 4
.Lloop16:
        vmovupd   0(%rdx),   %ymm2
        vmovupd  32(%rdx),   %ymm3
        vmovupd  64(%rdx),   %ymm4
        vmovupd  96(%rdx),   %ymm5
        vmulpd   %ymm1, %ymm2, %ymm2
        vmulpd   %ymm1, %ymm3, %ymm3
        vmulpd   %ymm1, %ymm4, %ymm4
        vmulpd   %ymm1, %ymm5, %ymm5
        vmovupd  %ymm2,   0(%rdx)
        vmovupd  %ymm3,  32(%rdx)
        vmovupd  %ymm4,  64(%rdx)
        vmovupd  %ymm5,  96(%rdx)
        prefetcht0 512(%rdx)            /* hint only; never faults */
        addq    $128, %rdx
        subq    $16, %rcx
        cmpq    $16, %rcx
        jge     .Lloop16

        /* ---- remainder: 4 doubles per iteration ----------------------- */
.Lrest4:
        cmpq    $4, %rcx
        jl      .Ltail

        .p2align 4
.Lloop4:
        vmovupd (%rdx), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rdx)
        addq    $32, %rdx
        subq    $4, %rcx
        cmpq    $4, %rcx
        jge     .Lloop4

        /* ---- scalar tail: 0..3 elements ------------------------------ */
.Ltail:
        testq   %rcx, %rcx
        jz      .Lexit

.Ltail1:
        vmulsd  (%rdx), %xmm0, %xmm2    /* xmm0 low lane holds a */
        vmovsd  %xmm2, (%rdx)
        addq    $8, %rdx
        decq    %rcx
        jnz     .Ltail1

.Lexit:
        vzeroupper
        ret
        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
