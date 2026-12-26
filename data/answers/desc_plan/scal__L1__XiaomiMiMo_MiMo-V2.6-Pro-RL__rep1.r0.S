/* scal: x[i] = a * x[i] for i = 0 .. n-1
 *
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI arguments on entry:
 *   %rdi   : n   (element count, n >= 1)
 *   %xmm0  : a   (scalar double multiplier, low 64 bits)
 *   %rsi   : x   (pointer to n doubles, only 8-byte alignment guaranteed)
 *
 * Register usage (all caller-saved, no callee-saved registers touched,
 * no stack frame, no calls):
 *   %rdi   : n                 (never modified)
 *   %rsi   : base pointer x    (never modified)
 *   %rcx   : walking pointer   (32-byte stride in vector phase,
 *                               8-byte stride in scalar tail)
 *   %rax   : scratch / bound   (end of vector region, then end of array)
 *   %xmm0  : a                 (kept intact for the scalar tail)
 *   %ymm1  : broadcast (a,a,a,a) for the vector phase
 *   %ymm2  : vector load/accumulator
 *   %xmm2  : scalar load/accumulator (not live at the same time as %ymm2)
 *
 * NOTE: the plan's use of %ymm0 for the broadcast would clobber %xmm0
 * (ymm0 and xmm0 alias), destroying the scalar `a` needed by the tail,
 * so the broadcast lives in %ymm1 and the vector data in %ymm2 instead.
 */

    .text
    .p2align 4
    .globl scal
    .type scal, @function
scal:
    .cfi_startproc

    /* n_vec = n & ~3  (number of elements covered by whole 4-wide blocks) */
    movq    %rdi, %rax
    andq    $-4, %rax

    /* end_vec = &x[n_vec] = x + 8*n_vec */
    leaq    (%rsi,%rax,8), %rax

    /* walking pointer at &x[0] */
    movq    %rsi, %rcx

    /* broadcast a into (a,a,a,a); %xmm0 stays untouched */
    vbroadcastsd %xmm0, %ymm1

    /* ---- vector phase: 4 doubles (32 bytes) per iteration ---- */
    .p2align 4
.Lvec:
    cmpq    %rax, %rcx
    jae     .Lvec_done
    vmovupd (%rcx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)
    addq    $32, %rcx
    jmp     .Lvec

.Lvec_done:
    /* end = &x[n] = x + 8*n  (n was never modified) */
    leaq    (%rsi,%rdi,8), %rax

    /* ---- scalar tail: n mod 4 elements (0..3) ---- */
    .p2align 4
.Lsca:
    cmpq    %rax, %rcx
    jae     .Ldone
    vmovsd  (%rcx), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx)
    addq    $8, %rcx
    jmp     .Lsca

.Ldone:
    vzeroupper
    ret

    .cfi_endproc
    .size scal, .-scal
