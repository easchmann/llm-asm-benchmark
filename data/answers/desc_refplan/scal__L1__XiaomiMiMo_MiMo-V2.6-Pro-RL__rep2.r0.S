/*  scal(n, a, x):  x[i] <- a * x[i]  for i = 0 .. n-1
 *
 *  System V AMD64:  n = rdi, a = xmm0, x = rsi
 *  Uses AVX + AVX2 (256-bit packed doubles, 4 elements per vector).
 */

        .text
        .globl  scal
        .type   scal, @function
        .p2align 4
scal:
        /* ymm0 <- a broadcast to all four 64-bit lanes
           (low lane of xmm0 is also a, reused for the scalar tail) */
        vbroadcastsd %xmm0, %ymm0

        movq    %rdi, %rax
        andq    $-4, %rax           /* rax = n & ~3 = end of vector part */
        xorl    %ecx, %ecx          /* ecx/rcx = i = 0 */

        .p2align 4
.Lvloop:
        cmpq    %rax, %rcx
        jae     .Lsloop             /* i >= n & ~3  ->  go to scalar loop */
        vmulpd  (%rsi,%rcx,8), %ymm0, %ymm1
        vmovupd %ymm1, (%rsi,%rcx,8)
        addq    $4, %rcx
        jmp     .Lvloop

        .p2align 4
.Lsloop:
        cmpq    %rdi, %rcx
        jae     .Ldone              /* i >= n  ->  finished */
        vmulsd  (%rsi,%rcx,8), %xmm0, %xmm1
        vmovsd  %xmm1, (%rsi,%rcx,8)
        addq    $1, %rcx
        jmp     .Lsloop

.Ldone:
        vzeroupper
        ret
        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
