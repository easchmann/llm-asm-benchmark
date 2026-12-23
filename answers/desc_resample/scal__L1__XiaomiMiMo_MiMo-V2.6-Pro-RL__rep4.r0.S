/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI:
 *   rdi = n   (number of elements, >= 1)
 *   xmm0 = a  (scaling factor)
 *   rsi = x   (pointer to n doubles, updated in place)
 *
 * Uses AVX (VEX-encoded) 256-bit packed doubles for the main work,
 * scalar/128-bit tails for leftovers.  No external calls.
 */

        .text
        .globl  scal
        .type   scal, @function
        .p2align 4
scal:
        vbroadcastsd %xmm0, %ymm1          /* ymm1 = a,a,a,a */
        testq   %rdi, %rdi
        jle     .Ldone

        /* ---- main loop: 16 doubles (2 cache lines worth) per pass ---- */
        movq    %rdi, %rcx
        shrq    $4, %rcx                   /* rcx = n / 16          */
        je      .Ltail

        .p2align 4
.Lloop16:
        vmulpd  %ymm1, (%rsi),   %ymm2
        vmulpd  %ymm1, 32(%rsi), %ymm3
        vmulpd  %ymm1, 64(%rsi), %ymm4
        vmulpd  %ymm1, 96(%rsi), %ymm5
        vmovupd %ymm2, (%rsi)
        vmovupd %ymm3, 32(%rsi)
        vmovupd %ymm4, 64(%rsi)
        vmovupd %ymm5, 96(%rsi)
        addq    $128, %rsi
        decq    %rcx
        jnz     .Lloop16

        /* ---- remainder: n % 16 elements, rsi already points at them ---- */
.Ltail:
        movq    %rdi, %rdx
        andq    $15, %rdx
        jz      .Ldone

        cmpq    $8, %rdx
        jb      .Ltail4
        vmulpd  %ymm1, (%rsi),   %ymm2
        vmulpd  %ymm1, 32(%rsi), %ymm3
        vmovupd %ymm2, (%rsi)
        vmovupd %ymm3, 32(%rsi)
        addq    $64, %rsi
        subq    $8, %rdx

.Ltail4:
        cmpq    $4, %rdx
        jb      .Ltail2
        vmulpd  %ymm1, (%rsi), %ymm2
        vmovupd %ymm2, (%rsi)
        addq    $32, %rsi
        subq    $4, %rdx

.Ltail2:
        cmpq    $2, %rdx
        jb      .Ltail1
        vmulpd  %xmm1, (%rsi), %xmm2
        vmovupd %xmm2, (%rsi)
        addq    $16, %rsi
        subq    $2, %rdx

.Ltail1:
        testq   %rdx, %rdx
        je      .Ldone
        vmulsd  %xmm1, (%rsi), %xmm2
        vmovsd  %xmm2, (%rsi)

.Ldone:
        vzeroupper
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
