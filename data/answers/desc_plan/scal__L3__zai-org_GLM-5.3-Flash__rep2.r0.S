/*  scal(long n, double a, double *x)
 *
 *  Multiplies every element of x[0..n-1] by a, in place.
 *
 *  System V AMD64 ABI:
 *    n  -> RDI
 *    a  -> XMM0 (low 64 bits)
 *    x  -> RSI
 *
 *  Register usage:
 *    RCX  : number of 4-double (32-byte) blocks, n / 4
 *    RDX  : tail count, n % 4
 *    RSI  : running pointer into x
 *    YMM0 : broadcast of a (4 lanes), used by the vector loop
 *    XMM2 : 2-lane broadcast of a, used for the tail pair
 *    XMM0 : scalar a, used for the final odd element
 *    YMM1/XMM1 : scratch
 *
 *  No callee-saved register is touched, no stack frame, no calls.
 */

    .text
    .globl  scal
    .type   scal, @function

scal:
    /* Broadcast a into all four lanes of YMM0 (AVX1). */
    vbroadcastsd    %xmm0, %ymm0

    /* Build a 2-lane broadcast of a in XMM2 for the tail pair:
       XMM2 = { a, a }. */
    vpunpcklqdq     %xmm0, %xmm0, %xmm2

    /* RCX = n / 4  (number of full 32-byte blocks) */
    movq            %rdi, %rcx
    shrq            $2,  %rcx

    /* RDX = n % 4  (0..3 leftover doubles) */
    movq            %rdi, %rdx
    andq            $3,  %rdx

    /* RSI already points at x[0]. */

    /* Skip the vector loop when n < 4. */
    testq           %rcx, %rcx
    jz              .Ltail

.Lvloop:
    /* Load 4 doubles (unaligned) and scale them in place. */
    vmovupd         (%rsi), %ymm1
    vmulpd          %ymm0, %ymm1, %ymm1
    vmovupd         %ymm1, (%rsi)
    addq            $32, %rsi
    decq            %rcx
    jnz             .Lvloop

.Ltail:
    /* Handle 2 leftover doubles at a time. */
    cmpq            $2, %rdx
    jb              .Lone
    vmovupd         (%rsi), %xmm1
    vmulpd          %xmm2, %xmm1, %xmm1
    vmovupd         %xmm1, (%rsi)
    addq            $16, %rsi
    subq            $2, %rdx

.Lone:
    /* Handle a single odd leftover double. */
    testq           %rdx, %rdx
    jz              .Ldone
    vmovsd          (%rsi), %xmm1
    vmulsd          %xmm0, %xmm1, %xmm1
    vmovsd          %xmm1, (%rsi)

.Ldone:
    /* Clear the upper YMM state before returning to SSE code. */
    vzeroupper
    ret

    .size   scal, .-scal
