/*
 *  void scal(long n, double a, double *x);
 *
 *  System V AMD64 ABI:  n -> rdi,  a -> xmm0,  x -> rsi
 *
 *  Computes  x[i] = a * x[i]  for i = 0 .. n-1  (in place).
 *
 *  SIMD strategy (no AVX-512):
 *    - 4 doubles / step  with 256-bit AVX  (vmulpd ymm)
 *    - 2 doubles / step  with 128-bit VEX (vmulpd xmm)
 *    - 1 double  / step  scalar            (vmulsd xmm)
 *  Unaligned accesses are used, so x may have any alignment.
 */

        .text
        .globl  scal
        .type   scal, @function
        .p2align 4
scal:
        testq   %rdi, %rdi              /* nothing to do if n <= 0      */
        jle     .Lzero

        /* broadcast a -> xmm1 = [a a] -> ymm1 = [a a a a] */
        vmovddup        %xmm0, %xmm1
        vinsertf128     $1, %xmm1, %ymm1, %ymm1

        movq    %rdi, %rdx
        andl    $3, %edx                /* rdx = n mod 4 (tail count)   */
        shrq    $2, %rdi                /* rdi = n / 4  (main trips)    */
        je      .Ltail

        .p2align 4
.Lloop4:
        vmovupd (%rsi), %ymm2           /* load 4 doubles               */
        vmulpd  %ymm1, %ymm2, %ymm2     /* * a                          */
        vmovupd %ymm2, (%rsi)           /* store back                   */
        addq    $32, %rsi
        subq    $1, %rdi
        jne     .Lloop4

.Ltail:
        testb   $2, %dl                 /* 2-element tail?              */
        je      .Ltail1
        vmovupd (%rsi), %xmm2
        vmulpd  %xmm1, %xmm2, %xmm2
        vmovupd %xmm2, (%rsi)
        addq    $16, %rsi

.Ltail1:
        testb   $1, %dl                 /* 1-element tail?              */
        je      .Ldone
        vmovsd  (%rsi), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi)

.Ldone:
        vzeroupper
.Lzero:
        ret
        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
