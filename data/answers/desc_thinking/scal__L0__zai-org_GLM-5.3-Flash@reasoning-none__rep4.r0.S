/*
 * scal(long n, double a, double *x)
 *
 * Computes: for (i = 0; i < n; i++) x[i] = a * x[i];
 *
 * System V AMD64 calling convention:
 *   arg 1: n -> %rdi        (long)
 *   arg 2: a -> %xmm0       (double)
 *   arg 3: x -> %rsi        (double *)
 *
 * Uses AVX (256-bit) for the main loop: 4 doubles per iteration.
 * Remaining 0..3 elements are handled with a 2-wide and a scalar tail.
 * x is treated as unaligned (vmovupd / vmovsd), so no alignment is assumed.
 */

    .text
    .globl  scal
    .type   scal, @function
    .p2align 4
scal:
    /* ---- build the multiplier broadcast -------------------------------- */
    /* %xmm1 = {a, a}                                                      */
    vmovddup    %xmm0, %xmm1
    /* %ymm0 = {a, a, a, a}                                                */
    vinsertf128 $1, %xmm1, %ymm1, %ymm0

    /* ---- split n into vector body count and remainder ------------------ */
    movq    %rdi, %rdx
    shrq    $2, %rdx             /* %rdx = n / 4  -> full 256-bit blocks  */
    movq    %rdi, %rcx
    andq    $3, %rcx             /* %rcx = n % 4  -> leftover elements   */

    /* ---- main loop: 4 doubles at a time --------------------------------- */
    .p2align 4
.Lvec_body:
    testq   %rdx, %rdx
    je      .Ltail
.Lvec_loop:
    vmovupd (%rsi), %ymm2        /* load 4 doubles (unaligned)           */
    vmulpd  %ymm0, %ymm2, %ymm2  /* multiply by broadcast a              */
    vmovupd %ymm2, (%rsi)        /* store back in place                  */
    addq    $32, %rsi
    decq    %rdx
    jne     .Lvec_loop

    /* ---- tail: handle remaining 1..3 elements --------------------------- */
.Ltail:
    testq   %rcx, %rcx
    je      .Ldone
    cmpq    $2, %rcx
    jae     .Ltail_two

.Ltail_one:                      /* exactly one element left             */
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi)
    jmp     .Ldone

.Ltail_two:                      /* two (or three) elements left         */
    vmovupd (%rsi), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2
    vmovupd %xmm2, (%rsi)
    addq    $16, %rsi
    subq    $2, %rcx
    jz      .Ldone               /* exactly one element still left       */
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi)

.Ldone:
    vzeroupper                   /* leave clean AVX state for the caller */
    xorl    %eax, %eax           /* void return                          */
    ret
    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
