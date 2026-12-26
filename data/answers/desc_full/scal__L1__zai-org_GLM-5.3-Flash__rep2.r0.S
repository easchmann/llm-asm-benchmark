/* void scal(long n, double a, double *x)
 *
 * Computes x[i] = a * x[i] for i in [0, n).
 *
 * System V AMD64 calling convention:
 *   %rdi  = n
 *   %xmm0 = a
 *   %rsi  = x
 *
 * Uses AVX: processes blocks of 4 doubles with vmulpd, then the
 * remaining 0-3 elements with scalar vmulsd. All stores use unaligned
 * moves so any pointer alignment works.
 */

    .text
    .globl  scal
    .type   scal, @function
scal:
    /* %rdi = n, %rsi = x, %xmm0 = a (low double) */

    movq    %rdi, %rcx              /* rcx = n                        */
    movq    %rsi, %r8               /* r8 = running pointer into x    */

    /* Broadcast the scalar multiplier to all lanes of a ymm register.
       %xmm0 still keeps the scalar value for the tail loop. */
    vbroadcastsd %xmm0, %ymm0

    /* Number of elements handled in vector chunks: n & ~3 */
    movq    %rcx, %rdx
    andq    $-4, %rdx
    jz      .Ltail                  /* n < 4: go straight to tail     */

    /* End pointer for the vectorized portion */
    leaq    (%r8,%rdx,8), %r9

.Lvec:
    vmovupd (%r8), %ymm1            /* load 4 doubles (unaligned OK)  */
    vmulpd  %ymm0, %ymm1, %ymm1     /* multiply by a                  */
    vmovupd %ymm1, (%r8)            /* store back in place            */
    addq    $32, %r8                /* advance 4 doubles              */
    cmpq    %r9, %r8
    jb      .Lvec

.Ltail:
    /* Handle the remaining n & 3 elements scalar-ly */
    andl    $3, %ecx
    je      .Ldone

.Ltail_loop:
    vmovsd  (%r8), %xmm1            /* load one double                */
    vmulsd  %xmm0, %xmm1, %xmm1     /* multiply by a                  */
    vmovsd  %xmm1, (%r8)            /* store back in place            */
    addq    $8, %r8
    decl    %ecx
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
    .type   scal, @function
