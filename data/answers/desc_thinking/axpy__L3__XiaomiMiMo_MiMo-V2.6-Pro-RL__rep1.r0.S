/* axpy: y[i] += a * x[i]  for i = 0 .. n-1  (x and y do not overlap)

   System V AMD64 ABI arguments:
       rdi = n   (n >= 1)
       xmm0 = a
       rsi = &x[0]
       rdx = &y[0]

   Build: as --64 axpy.S -o axpy.o   (AVX2 capable CPU assumed)
*/

        .text
        .p2align 5
        .globl  axpy
        .type   axpy, @function
axpy:
        vbroadcastsd %xmm0, %ymm8       /* ymm8 = [a a a a] ; xmm0 keeps a */

        /* Small case: 1..3 elements -> element-wise loop */
        cmpq    $4, %rdi
        jb      .Lscalar

        /* ---- main loop: 8 doubles (2 x 256 bits) per iteration ---- */
        movq    %rdi, %rax
        shrq    $3, %rax                /* rax = n / 8  (number of big blocks) */
        testq   %rax, %rax
        jz      .Ltry4

        .p2align 4
.Lloop8:
        vmovupd (%rsi), %ymm1
        vmovupd 32(%rsi), %ymm3
        vmulpd  %ymm1, %ymm8, %ymm1     /* a*x[i]   */
        vmulpd  %ymm3, %ymm8, %ymm3     /* a*x[i+4] */
        vaddpd  (%rdx), %ymm1, %ymm1    /* + y[i]   */
        vaddpd  32(%rdx), %ymm3, %ymm3  /* + y[i+4] */
        vmovupd %ymm1, (%rdx)
        vmovupd %ymm3, 32(%rdx)
        addq    $64, %rsi
        addq    $64, %rdx
        decq    %rax
        jnz     .Lloop8

        /* ---- tail: at most 7 elements remain ---- */
.Ltry4:
        andq    $7, %rdi                /* rdi = n % 8  (0..7) */
        jz      .Ldone
        cmpq    $4, %rdi
        jb      .Lscalar                /* 1..3 left */

        /* one 4-wide vector block */
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm1, %ymm8, %ymm1
        vaddpd  (%rdx), %ymm1, %ymm1
        vmovupd %ymm1, (%rdx)
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rdi
        jz      .Ldone

        /* ---- scalar tail: 1..3 elements (also entry for n < 4) ---- */
        .p2align 4
.Lscalar:
        vmovsd  (%rsi), %xmm1
        vmulsd  %xmm1, %xmm0, %xmm1     /* a * x[i] */
        vaddsd  (%rdx), %xmm1, %xmm1     /* + y[i]   */
        vmovsd  %xmm1, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lscalar

.Ldone:
        vzeroupper                      /* avoid VEX -> non-VEX penalty later */
        ret

        .size   axpy, .-axpy
        .section .note.GNU-stack,"",@progbits
