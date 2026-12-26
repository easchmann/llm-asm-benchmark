/* axpy: y[i] <- a * x[i] + y[i],  i = 0 .. n-1
 *
 * System V AMD64:   rdi = n, xmm0 = a, rsi = x, rdx = y
 * Uses AVX (256-bit vectors of 4 doubles) + scalar tail.
 * All loads/stores are unaligned (vmovupd / vmovsd).
 */

        .text
        .globl  axpy
        .type   axpy, @function
axpy:
        vbroadcastsd    %xmm0, %ymm0            /* ymm0 = a in all 4 lanes        */
        movq            %rdi, %rax
        andq            $-4, %rax               /* rax = n & ~3 (elem. 1)         */
        xorl            %ecx, %ecx              /* i = 0                          */

        /* ---------- vector part: 4 doubles per iteration ---------- */
        cmpq            %rax, %rcx
        jae             .Lscalar                /* n < 4 -> no vector work        */
.Lvec_loop:
        vmovupd         (%rsi,%rcx,8), %ymm1    /* x[i..i+3]                      */
        vmulpd          %ymm0, %ymm1, %ymm1     /* a * x[i..i+3]                  */
        vmovupd         (%rdx,%rcx,8), %ymm2    /* y[i..i+3]                      */
        vaddpd          %ymm1, %ymm2, %ymm2
        vmovupd         %ymm2, (%rdx,%rcx,8)    /* y[i..i+3] += a * x[i..i+3]     */
        addq            $4, %rcx
        cmpq            %rax, %rcx
        jb              .Lvec_loop

        /* ---------- scalar tail: remaining n mod 4 elements -------- */
        /* here rcx == rax == n & ~3, and ymm0/xmm0 still hold a        */
.Lscalar:
        cmpq            %rdi, %rcx
        jae             .Ldone
.Lscalar_loop:
        vmovsd          (%rsi,%rcx,8), %xmm1    /* x[i]                           */
        vmulsd          %xmm0, %xmm1, %xmm1     /* a * x[i] (xmm0 lane 0 = a)     */
        vaddsd          (%rdx,%rcx,8), %xmm1, %xmm1
        vmovsd          %xmm1, (%rdx,%rcx,8)    /* y[i] += a * x[i]               */
        addq            $1, %rcx
        cmpq            %rdi, %rcx
        jb              .Lscalar_loop

.Ldone:
        vzeroupper
        ret

        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
