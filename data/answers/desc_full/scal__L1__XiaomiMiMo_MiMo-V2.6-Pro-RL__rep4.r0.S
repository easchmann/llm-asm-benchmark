/*
 *  void scal(long n, double a, double *x);
 *
 *  System V AMD64 ABI:
 *      n   -> %rdi
 *      a   -> %xmm0
 *      x   -> %rsi
 *
 *  x[i] = a * x[i]  for i = 0 .. n-1,  done in place.
 *
 *  Uses AVX (256-bit) for the bulk, 128-bit for a 2-element tail
 *  and a scalar op for the final odd element.
 *  Loads/stores are unaligned-safe (AVX has no alignment penalty).
 */

        .text
        .globl  scal
        .type   scal, @function
        .p2align 5
scal:
        /* broadcast the scalar a */
        vbroadcastsd    %xmm0, %ymm0            /* ymm0 = a a a a            */
        vmovddup        %xmm0, %xmm1            /* xmm1 = a a  (low half=a)  */

        cmpq    $4, %rdi
        jl      .L_tail

        /* ---- main loop: 4 doubles (32 bytes) per iteration ---- */
        .p2align 5
.Lloop4:
        vmovupd (%rsi), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm2, (%rsi)
        addq    $32, %rsi
        subq    $4, %rdi
        cmpq    $4, %rdi
        jge     .Lloop4

.Ltail:
        /* ---- 2 doubles at a time ---- */
        cmpq    $2, %rdi
        jl      .Ltail1
        vmovupd (%rsi), %xmm2
        vmulpd  %xmm1, %xmm2, %xmm2
        vmovupd %xmm2, (%rsi)
        addq    $16, %rsi
        subq    $2, %rdi

.Ltail1:
        /* ---- last single element, if any ---- */
        testq   %rdi, %rdi
        jz      .Ldone
        vmovsd  (%rsi), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi)

.Ldone:
        vzeroupper
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
