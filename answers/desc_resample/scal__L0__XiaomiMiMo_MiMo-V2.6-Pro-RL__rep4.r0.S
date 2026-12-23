/*
 *  void scal(long n, double a, double *x);
 *
 *  System V AMD64 ABI:  n  -> %rdi
 *                       a  -> %xmm0
 *                       x  -> %rsi
 *
 *  Computes, in place:  x[i] *= a   for i = 0 .. n-1
 */

        .text
        .globl  scal
        .type   scal, @function
        .align  16
scal:
        # --- n <= 0: nothing to do -------------------------------------
        testq   %rdi, %rdi
        jle     .Ldone

        # --- broadcast the scalar a ------------------------------------
        vmovddup    %xmm0, %xmm5               # xmm5 = (a, a)          (AVX)
        vinsertf128 $1, %xmm5, %ymm5, %ymm0    # ymm0 = (a, a, a, a)
        #   note: low 128 bits of %ymm0 = %xmm5 = (a, a), so %xmm0[0] == a
        #         and %xmm5 == (a, a) are the 2-wide and 1-wide constants.

        movq    %rdi, %rcx                     # remaining element count
        cmpq    $4, %rcx
        jb      .Ltail

        # --- main loop: 4 doubles per iteration ------------------------
        .align  16
.Lloop4:
        vmulpd  (%rsi), %ymm0, %ymm1           # ymm1 = a * x[i..i+3]
        vmovupd %ymm1, (%rsi)                  # unaligned store: x[] = ymm1
        addq    $32, %rsi
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lloop4

        # --- tail: 2 + 1 ----------------------------------------------
.Ltail:
        cmpq    $2, %rcx
        jb      .Ltail1                        # rcx == 1
        vmulpd  (%rsi), %xmm5, %xmm1           # 2-wide multiply
        vmovupd %xmm1, (%rsi)
        addq    $16, %rsi
        subq    $2, %rcx
        jz      .Ldone                         # rcx == 0

.Ltail1:
        vmulsd  (%rsi), %xmm0, %xmm1           # scalar multiply, a in xmm0[0]
        vmovsd  %xmm1, (%rsi)

        # --- epilogue --------------------------------------------------
.Ldone:
        vzeroupper
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
