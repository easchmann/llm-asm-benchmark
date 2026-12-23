/* void scal(long n, double a, double *x);            */
/* System V AMD64: n = rdi, a = xmm0, x = rsi          */
/* Multiplies x[0..n-1] by a in place.                 */

        .text
        .p2align 4
        .globl  scal
        .type   scal, @function
scal:
        testq   %rdi, %rdi              /* n <= 0 -> nothing to do          */
        jle     .Ldone

        vbroadcastsd %xmm0, %ymm1       /* ymm1 = a,a,a,a                   */
        movq    %rdi, %rcx              /* rcx = remaining elements         */

        /* ---- main loop: 4 doubles (32 bytes) per iteration ---- */
        .p2align 4
.Lloop4:
        cmpq    $4, %rcx
        jb      .Ltail2
        vmovupd (%rsi), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rsi)
        addq    $32, %rsi
        subq    $4, %rcx
        jmp     .Lloop4

        /* ---- tail: 2 doubles ---- */
.Ltail2:
        cmpq    $2, %rcx
        jb      .Ltail1
        vmovupd (%rsi), %xmm2           /* lane 0,1 of the broadcast value  */
        vmulpd  %xmm1, %xmm2, %xmm2
        vmovupd %xmm2, (%rsi)
        addq    $16, %rsi
        subq    $2, %rcx

        /* ---- tail: 1 double ---- */
.Ltail1:
        testq   %rcx, %rcx
        jz      .Ldone
        vmulsd  (%rsi), %xmm1, %xmm2
        vmovsd  %xmm2, (%rsi)

.Ldone:
        vzeroupper
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
