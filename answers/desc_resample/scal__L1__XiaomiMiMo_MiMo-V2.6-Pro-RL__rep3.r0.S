/*
 * void scal(long n, double a, double *x);
 *
 *   for (i = 0; i < n; i++) x[i] = a * x[i];
 *
 * System V AMD64: n = rdi, a = xmm0, x = rsi  (x updated in place).
 * All floating point instructions are VEX-encoded (AVX); the vector loop
 * processes 4 doubles per ymm register, unrolled to 8 per iteration.
 * No calls are made and no callee-saved registers are touched.
 */
        .text
        .globl  scal
        .type   scal, @function
        .p2align 4

scal:
        testq   %rdi, %rdi
        jle     .Ldone

        /* ymm0 = (a,a,a,a);  xmm0[63:0] keeps 'a' for the scalar peels. */
        vmovsd  %xmm0, -8(%rsp)              /* red zone: no rsp adjust  */
        vbroadcastsd -8(%rsp), %ymm0

        /* head: scalar steps so the vector loop is 32-byte aligned      */
        movq    %rdi, %rdx                   /* rdx = elements remaining */
        movq    %rsi, %rcx
        negq    %rcx
        andl    $31, %ecx                    /* 0..31 bytes to alignment */
        shrl    $3, %ecx                     /* 0..3 elements            */
        cmpq    %rdx, %rcx
        jbe     .Lhead_set
        movl    %edx, %ecx                   /* n < needed head          */
.Lhead_set:
        subq    %rcx, %rdx
        testl   %ecx, %ecx
        je      .Lvec

.Lhead:
        vmulsd  (%rsi), %xmm0, %xmm1
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        decl    %ecx
        jne     .Lhead

        .p2align 4
.Lvec:
        cmpq    $8, %rdx
        jb      .Lvec4
        vmovupd (%rsi), %ymm1
        vmovupd 32(%rsi), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm1, (%rsi)
        vmovupd %ymm2, 32(%rsi)
        addq    $64, %rsi
        subq    $8, %rdx
        jmp     .Lvec

        .p2align 4
.Lvec4:
        cmpq    $4, %rdx
        jb      .Ltail
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        subq    $4, %rdx

.Ltail:
        testq   %rdx, %rdx
        je      .Ldone
.Ltail1:
        vmulsd  (%rsi), %xmm0, %xmm1
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        decq    %rdx
        jne     .Ltail1

.Ldone:
        vzeroupper
        ret

        .size   scal, .-scal
        .section .note.GNU-stack,"",@progbits
