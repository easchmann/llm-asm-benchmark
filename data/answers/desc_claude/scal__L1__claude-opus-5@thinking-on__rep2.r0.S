/* call-id: 198532 */
/* void scal(long n, double a, double *x)
 *   n    -> %rdi
 *   a    -> %xmm0
 *   x    -> %rsi
 *
 * x[i] <- a * x[i]  for i in [0, n)
 */

        .text
        .globl  scal
        .type   scal, @function
scal:
        test    %rdi, %rdi
        jle     .Lret                   /* nothing to do (n >= 1 per contract) */

        vbroadcastsd %xmm0, %ymm1       /* ymm1 = { a, a, a, a }  (AVX2) */

        mov     %rdi, %rdx              /* rdx = remaining elements */
        xor     %rax, %rax              /* rax = current index      */

        /* ---- main loop: 16 doubles (4 x ymm) per iteration ---- */
        cmp     $16, %rdx
        jl      .Lblk4
.Lblk16:
        vmulpd  (%rsi,%rax,8),    %ymm1, %ymm2
        vmulpd  32(%rsi,%rax,8),  %ymm1, %ymm3
        vmulpd  64(%rsi,%rax,8),  %ymm1, %ymm4
        vmulpd  96(%rsi,%rax,8),  %ymm1, %ymm5
        vmovupd %ymm2, (%rsi,%rax,8)
        vmovupd %ymm3, 32(%rsi,%rax,8)
        vmovupd %ymm4, 64(%rsi,%rax,8)
        vmovupd %ymm5, 96(%rsi,%rax,8)
        add     $16, %rax
        sub     $16, %rdx
        cmp     $16, %rdx
        jge     .Lblk16

        /* ---- 4 doubles at a time ---- */
.Lblk4:
        cmp     $4, %rdx
        jl      .Ltail
.Lblk4loop:
        vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
        vmovupd %ymm2, (%rsi,%rax,8)
        add     $4, %rax
        sub     $4, %rdx
        cmp     $4, %rdx
        jge     .Lblk4loop

        /* ---- scalar tail (0..3 elements) ---- */
.Ltail:
        test    %rdx, %rdx
        jle     .Lend
.Ltailloop:
        vmulsd  (%rsi,%rax,8), %xmm0, %xmm2
        vmovsd  %xmm2, (%rsi,%rax,8)
        add     $1, %rax
        sub     $1, %rdx
        jnz     .Ltailloop

.Lend:
        vzeroupper
.Lret:
        ret
        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
