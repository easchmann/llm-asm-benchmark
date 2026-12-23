/* scal: void scal(long n, double a, double *x) */
.text
.globl scal
scal:
    /* n in rdi, a in xmm0, x in rsi */
    testq   %rdi, %rdi
    jle     .Lend                /* if n <= 0, return (n >= 1 normally) */

    /* broadcast scalar a to all lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* vector loop: process n/4 groups of doubles */
    movq    %rdi, %rax
    shrq    $2, %rax              /* rax = n / 4 (floor) */
    testq   %rax, %rax
    je      .Lscalar

.Lvec_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi             /* move to next 4 doubles */
    decq    %rax
    jnz     .Lvec_loop

.Lscalar:
    /* scalar remainder: n % 4 */
    movq    %rdi, %rax
    andq    $3, %rax
    je      .Lend

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rax
    jnz     .Lscalar_loop

.Lend:
    vzeroupper                    /* clear upper YMM state */
    ret
