/*
 * void scal(long n, double a, double *x)
 *
 * x = a * x   (element-wise scaling of a vector of n doubles)
 *
 * System V AMD64 calling convention:
 *   RDI = n
 *   XMM0 = a
 *   RSI = x
 *
 * GNU assembler, AT&T syntax. Uses AVX (VEX-encoded) instructions.
 */

    .text
    .globl scal
    .type  scal, @function
scal:
    /* YMM0 = [a, a, a, a]; XMM0 (low half) still = [a, a] for the scalar tail */
    vbroadcastsd %xmm0, %ymm0

    /* RCX = element counter, RAX = walk pointer over the array */
    movq    %rdi, %rcx
    movq    %rsi, %rax

    /* ---- Loop A: 8 doubles (2 x 4-lane YMM vectors) per iteration ---- */
.LloopA:
    cmpq    $8, %rcx
    jb      .LloopB
    vmovupd (%rax), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rax)
    vmovupd 32(%rax), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, 32(%rax)
    addq    $64, %rax
    subq    $8, %rcx
    jmp     .LloopA

    /* ---- Loop B: 4 doubles (1 x 4-lane YMM vector) per iteration ---- */
.LloopB:
    cmpq    $4, %rcx
    jb      .LloopC
    vmovupd (%rax), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rax)
    addq    $32, %rax
    subq    $4, %rcx
    jmp     .LloopB

    /* ---- Loop C: scalar tail, 1 double per iteration (remainder 1..3) ---- */
.LloopC:
    testq   %rcx, %rcx
    jz      .Ldone
    vmovsd  (%rax), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    addq    $8, %rax
    subq    $1, %rcx
    jmp     .LloopC

.Ldone:
    /* All FP instructions above are VEX-encoded, so vzeroupper is not
       required for correctness; included as cheap hygiene. */
    vzeroupper
    ret

    .size scal, .-scal
