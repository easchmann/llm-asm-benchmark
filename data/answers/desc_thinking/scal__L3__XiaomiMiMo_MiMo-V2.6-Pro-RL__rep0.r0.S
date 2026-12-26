/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI:  n = %rdi,  a = %xmm0,  x = %rdx
 *
 * Computes x[i] = x[i] * a for i = 0 .. n-1, in place.
 *
 * Pure multiply (vmulpd/vmulsd, never FMA) so every element is computed
 * exactly like the scalar C expression `x[i] * a`.
 * Unaligned loads/stores are used, so any pointer alignment works.
 */

        .text
        .p2align 4
        .globl  scal
        .type   scal, @function
scal:
        testq   %rdi, %rdi              # n <= 0? (n is normally >= 1)
        jle     .Ldone

        movq    %rdx, %rax              # rax = running pointer into x
        movq    %rdi, %rcx              # rcx = remaining count

        vbroadcastsd %xmm0, %ymm0       # ymm0 = (a, a, a, a)
                                        # (xmm0 low half now = (a, a),
                                        #  xmm0 low 64 bits = a)

        # ---- 8 elements per iteration (2 x ymm) ----
        cmpq    $8, %rcx
        jb      .Llt8

        .p2align 4
.Lloop8:
        vmovupd (%rax), %ymm1
        vmovupd 32(%rax), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm1, (%rax)
        vmovupd %ymm2, 32(%rax)
        addq    $64, %rax
        subq    $8, %rcx
        cmpq    $8, %rcx
        jae     .Lloop8

        # ---- 4 elements (1 ymm) ----
.Llt8:
        cmpq    $4, %rcx
        jb      .Llt4
        vmovupd (%rax), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rax)
        addq    $32, %rax
        subq    $4, %rcx

        # ---- 2 elements (1 xmm) ----
.Llt4:
        cmpq    $2, %rcx
        jb      .Llt2
        vmovupd (%rax), %xmm1
        vmulpd  %xmm0, %xmm1, %xmm1     # xmm0 = (a, a) here
        vmovupd %xmm1, (%rax)
        addq    $16, %rax
        subq    $2, %rcx

        # ---- 1 element (scalar) ----
.Llt2:
        testq   %rcx, %rcx
        jz      .Ldone
        vmovsd  (%rax), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1     # xmm0 low 64 bits = a
        vmovsd  %xmm1, (%rax)

.Ldone:
        vzeroupper
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
