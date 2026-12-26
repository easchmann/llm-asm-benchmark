/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI:  rdi = n,  xmm0 = a,  rdx = x
 * Computes x[i] = a * x[i] for i = 0 .. n-1 (n >= 1).
 *
 * GNU assembler, AT&T syntax.  Uses AVX/AVX2 (no AVX-512).
 */

    .file   "scal.s"
    .text
    .p2align 4
    .globl  scal
    .type   scal, @function
scal:
    /* ymm0 = a in all four double lanes (xmm0 still holds a). */
    vbroadcastsd    %xmm0, %ymm0

    /* rax = running pointer into x */
    movq            %rdx, %rax

    /* --- main loop: 8 doubles (2 x ymm) per iteration --------------- */
    cmpq            $8, %rdi
    jl              .Lrest4

    .p2align 4
.Lloop8:
    vmovupd         (%rax), %ymm1
    vmovupd         32(%rax), %ymm2
    vmulpd          %ymm0, %ymm1, %ymm1
    vmulpd          %ymm0, %ymm2, %ymm2
    vmovupd         %ymm1, (%rax)
    vmovupd         %ymm2, 32(%rax)
    addq            $64, %rax
    subq            $8, %rdi
    cmpq            $8, %rdi
    jge             .Lloop8

    /* --- one 4-wide block if fewer than 8 elements remain ----------- */
.Lrest4:
    cmpq            $4, %rdi
    jl              .Ltail
    vmovupd         (%rax), %ymm1
    vmulpd          %ymm0, %ymm1, %ymm1
    vmovupd         %ymm1, (%rax)
    addq            $32, %rax
    subq            $4, %rdi

    /* --- tail: remaining count is 0, 1, 2 or 3 --------------------- */
.Ltail:
    testb           $2, %dil              /* 2 elements with xmm1 */
    jz              .Ltail1
    vmovupd         (%rax), %xmm1
    vmulpd          %xmm0, %xmm1, %xmm1   /* xmm0's low 2 lanes == a */
    vmovupd         %xmm1, (%rax)
    addq            $16, %rax

.Ltail1:
    testb           $1, %dil              /* final element */
    jz              .Ldone
    vmovsd          (%rax), %xmm1
    vmulsd          %xmm0, %xmm1, %xmm1
    vmovsd          %xmm1, (%rax)

.Ldone:
    /* Clean upper halves of all ymm registers before returning. */
    vzeroupper
    ret

    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
