/* scal: x = a * x  (in place), n >= 1
   void scal(long n, double a, double *x)
   System V AMD64: n in %rdi, a in %xmm0, x in %rsi
   Uses AVX/AVX2 (no AVX-512). Leaf function: no stack, no calls.          */

        .text
        .globl  scal
        .type   scal, @function
scal:
        /* ymm2 = [a,a,a,a]; its low half xmm2 = [a,a]                      */
        vbroadcastsd %xmm0, %ymm2

        /* rdx = 8 * (n & ~3): byte end of the 4-wide main region           */
        movq    %rdi, %rdx
        andq    $-4, %rdx
        salq    $3, %rdx

        /* rax = running byte offset, starts at 0                           */
        xorl    %eax, %eax

        /* main loop: groups of 4 doubles (32 bytes), unaligned accesses    */
.Lloop:
        cmpq    %rdx, %rax
        jae     .Ltail2
        vmovupd (%rsi,%rax), %ymm1
        vmulpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi,%rax)
        addq    $32, %rax
        jmp     .Lloop

        /* 2-element tail: taken iff n & 2 != 0                             */
.Ltail2:
        testb   $2, %dil
        je      .Ltail1
        vmovupd (%rsi,%rax), %xmm1
        vmulpd  %xmm2, %xmm1, %xmm1
        vmovupd %xmm1, (%rsi,%rax)
        addq    $16, %rax

        /* 1-element tail: taken iff n & 1 != 0                             */
.Ltail1:
        testb   $1, %dil
        je      .Ldone
        vmovsd  (%rsi,%rax), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi,%rax)

.Ldone:
        vzeroupper
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
