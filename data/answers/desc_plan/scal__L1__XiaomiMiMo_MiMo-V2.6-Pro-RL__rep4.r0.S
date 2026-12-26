/* scal(n, a, x)  --  x[i] <- a * x[i]   for i = 0 .. n-1
 *
 * System V AMD64 entry state:
 *   %rdi   = n  (long, n >= 1)
 *   %xmm0  = a  (double)
 *   %rsi   = x  (double *, n elements, updated in place)
 *
 * GNU assembler, AT&T syntax.  SSE2 / AVX / AVX2 only (no AVX-512), no calls.
 */

        .text
        .globl  scal
        .type   scal, @function

scal:
        /* ---- setup -------------------------------------------------- */
        movq    %rdi, %rcx              /* %rcx = n                       */
        andq    $7, %rdi                /* %rdi = r = n & 7               */
        shrq    $3, %rcx                /* %rcx = q = floor(n/8)          */
        /* %rsi = x is already the running pointer p                      */
        /* %ymm1 = a broadcast to all four 64-bit lanes (AVX2 reg form)  */
        vbroadcastsd %xmm0, %ymm1

        testq   %rcx, %rcx
        jz      .Ltail                  /* n < 8: no vector work at all   */

        /* ---- vector loop: 2 * 4 doubles = 8 doubles per iteration ---- */
        /* invariant: %rsi == x + 64*i, %rcx == remaining groups          */
        .p2align 4
.Lloop:
        vmovupd (%rsi), %ymm2           /* x[8i+0 .. 8i+3]                */
        vmovupd 32(%rsi), %ymm3         /* x[8i+4 .. 8i+7]                */
        vmulpd  %ymm1, %ymm2, %ymm2
        vmulpd  %ymm1, %ymm3, %ymm3
        vmovupd %ymm2, (%rsi)
        vmovupd %ymm3, 32(%rsi)
        addq    $64, %rsi               /* p += 64 bytes                  */
        decq    %rcx
        jnz     .Lloop

.Ltail:
        /* ---- remainder: r = n & 7 elements, split as 4 + 2 + 1 -------- */
        /* %rsi points at x[8q], exactly the first remainder element      */
        testb   $4, %dil
        jz      .Lno4
        vmovupd (%rsi), %ymm2           /* 4 doubles                      */
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rsi)
        addq    $32, %rsi
.Lno4:
        testb   $2, %dil
        jz      .Lno2
        vmovupd (%rsi), %xmm2           /* 2 doubles, %xmm1 == [a, a]     */
        vmulpd  %xmm1, %xmm2, %xmm2
        vmovupd %xmm2, (%rsi)
        addq    $16, %rsi
.Lno2:
        testb   $1, %dil
        jz      .Lno1
        vmovsd  (%rsi), %xmm2           /* last single double, %xmm0 == a */
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi)
.Lno1:

        vzeroupper                      /* cheap; protects the caller     */
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
