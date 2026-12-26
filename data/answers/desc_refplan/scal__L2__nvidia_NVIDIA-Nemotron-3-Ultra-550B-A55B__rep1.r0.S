/* scal.S - BLAS dscal equivalent: x = a * x */
/* System V AMD64 ABI: rdi=n, rsi=x, xmm0=a */

.text
.globl scal
.type scal, @function
scal:
    /* rax = n rounded down to multiple of 4 */
    movq    %rdi, %rax
    andq    $-4, %rax

    /* rcx = element index i */
    xorq    %rcx, %rcx

    /* ymm0 = [a, a, a, a] */
    vbroadcastsd %xmm0, %ymm0

    /* ---------- vector loop: 4 doubles per iteration ---------- */
.Lvec_loop:
    cmpq    %rax, %rcx
    jge     .Lscalar_loop

    vmovupd (%rsi, %rcx, 8), %ymm1        /* load  x[i..i+3] */
    vmulpd  %ymm0, %ymm1, %ymm1           /* ymm1 *= a         */
    vmovupd %ymm1, (%rsi, %rcx, 8)        /* store x[i..i+3]   */

    addq    $4, %rcx
    jmp     .Lvec_loop

    /* ---------- scalar tail: 1 double per iteration ---------- */
.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Lend

    vmovsd  (%rsi, %rcx, 8), %xmm1        /* load  x[i] */
    vmulsd  %xmm0, %xmm1, %xmm1           /* xmm1 *= a  */
    vmovsd  %xmm1, (%rsi, %rcx, 8)        /* store x[i] */

    incq    %rcx
    jmp     .Lscalar_loop

.Lend:
    vzeroupper
    ret

.size scal, .-scal
