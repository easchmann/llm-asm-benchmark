/* gesummv: y = alpha * (A*x) + beta * (B*x), with tmp used for A*x.
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *   n     -> rdi
 *   alpha -> xmm0
 *   beta  -> xmm1
 *   A     -> rdx
 *   B     -> rcx
 *   tmp   -> r8
 *   x     -> r9
 *   y     -> 8(%rsp) on entry
 */

    .text
    .p2align 4
    .globl gesummv
    .type  gesummv, @function
gesummv:
    push   %rbx
    push   %r12
    push   %r13

    mov    %rdi, %rbx              /* rbx = n                       */
    mov    %r9,  %r12              /* r12 = x (constant base)       */
    mov    32(%rsp), %r13          /* r13 = y                       */

    vbroadcastsd %xmm0, %ymm0     /* ymm0 = alpha in all lanes     */
    vbroadcastsd %xmm1, %ymm1     /* ymm1 = beta  in all lanes     */

.Lrow:                            /* one row per iteration; rdi = rows left */
    vxorpd %ymm5, %ymm5, %ymm5    /* accA (A[i][:]*x)              */
    vxorpd %ymm6, %ymm6, %ymm6    /* accB (B[i][:]*x)              */

    mov    %r12, %rsi              /* current x pointer             */
    mov    %rdx, %r10              /* current A row pointer         */
    mov    %rcx, %r11              /* current B row pointer         */
    mov    %rbx, %rax              /* remaining column count        */

.Lvec:                            /* main loop: 4 doubles at a time */
    cmp    $4, %rax
    jb     .Ltail
    vmovupd (%rsi), %ymm2         /* x[j..j+3]                     */
    vmulpd (%r10), %ymm2, %ymm3
    vaddpd %ymm3, %ymm5, %ymm5
    vmulpd (%r11), %ymm2, %ymm4
    vaddpd %ymm4, %ymm6, %ymm6
    add    $32, %rsi
    add    $32, %r10
    add    $32, %r11
    sub    $4, %rax
    jne    .Lvec

.Ltail:                           /* scalar tail (0..3 elements)   */
    vxorpd %xmm4, %xmm4, %xmm4    /* scalar acc for B part         */
    vxorpd %xmm7, %xmm7, %xmm7    /* scalar acc for A part         */
    test   %rax, %rax
    je     .Lred
.Lt1:
    vmovsd (%rsi), %xmm2          /* x[j]                          */
    vmulsd (%r10), %xmm2, %xmm3   /* x[j] * A[i][j]                */
    vaddsd %xmm3, %xmm7, %xmm7
    vmulsd (%r11), %xmm2, %xmm3   /* x[j] * B[i][j]                */
    vaddsd %xmm3, %xmm4, %xmm4
    add    $8, %rsi
    add    $8, %r10
    add    $8, %r11
    dec    %rax
    jne    .Lt1

.Lred:
    /* reduce accA -> dotA */
    vextractf128 $1, %ymm5, %xmm2
    vaddpd  %xmm5, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vaddsd  %xmm7, %xmm2, %xmm2   /* dotA = sum_j A[i][j]*x[j]     */
    vmovsd  %xmm2, (%r8)          /* tmp[i] = dotA                 */

    /* reduce accB -> dotB */
    vextractf128 $1, %ymm6, %xmm3
    vaddpd  %xmm6, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vaddsd  %xmm4, %xmm3, %xmm3   /* dotB = sum_j B[i][j]*x[j]     */

    /* y[i] = alpha*tmp[i] + beta*dotB */
    vmulsd  %xmm1, %xmm3, %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13)         /* y[i]                          */

    /* advance row pointers by n doubles */
    lea    (%rdx,%rbx,8), %rdx
    lea    (%rcx,%rbx,8), %rcx
    lea    (%r8,%rbx,8),  %r8
    lea    (%r13,%rbx,8), %r13
    dec    %rdi
    jne    .Lrow

    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size gesummv, .-gesummv
