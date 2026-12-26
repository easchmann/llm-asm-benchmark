        .text
        .globl  scal
        .type   scal, @function
        .align  16
/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI:
 *      %rdi     = n   (number of doubles, >= 1)
 *      %xmm0    = a   (scalar)
 *      %rsi     = x   (pointer to n doubles, updated in place)
 *
 * Computes x[i] = a * x[i] for i = 0 .. n-1.
 */
scal:
        .cfi_startproc

        vbroadcastsd    %xmm0, %ymm1        /* ymm1 = a a a a   (xmm1 = a a) */

        movq            %rdi, %rax
        shrq            $3, %rax            /* rax = n / 8  (# of 8-wide blocks) */
        jz              .Ltail4

        .p2align 4
.Lloop8:
        vmovupd         (%rsi), %ymm0
        vmovupd         32(%rsi), %ymm2
        vmulpd          %ymm1, %ymm0, %ymm0
        vmulpd          %ymm1, %ymm2, %ymm2
        vmovupd         %ymm0, (%rsi)
        vmovupd         %ymm2, 32(%rsi)
        addq            $64, %rsi
        decq            %rax
        jnz             .Lloop8

.Ltail4:
        testq           $4, %rdi            /* bit 2: 4 elements left */
        jz              .Ltail2
        vmovupd         (%rsi), %ymm0
        vmulpd          %ymm1, %ymm0, %ymm0
        vmovupd         %ymm0, (%rsi)
        addq            $32, %rsi

.Ltail2:
        testq           $2, %rdi            /* bit 1: 2 elements left */
        jz              .Ltail1
        vmovupd         (%rsi), %xmm0
        vmulpd          %xmm1, %xmm0, %xmm0
        vmovupd         %xmm0, (%rsi)
        addq            $16, %rsi

.Ltail1:
        testq           $1, %rdi            /* bit 0: 1 element left */
        jz              .Ldone
        vmovsd          (%rsi), %xmm0
        vmulsd          %xmm1, %xmm0, %xmm0
        vmovsd          %xmm0, (%rsi)

.Ldone:
        vzeroupper
        ret

        .cfi_endproc
        .size   scal, .-scal

        .section        .note.GNU-stack,"",@progbits
