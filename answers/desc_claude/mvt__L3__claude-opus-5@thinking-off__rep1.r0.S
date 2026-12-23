    .text
    .globl  mvt
    .type   mvt, @function

/* void mvt(long n, double *x1, double *x2,
            const double *y_1, const double *y_2, const double *A)
 *
 * rdi = n
 * rsi = x1
 * rdx = x2
 * rcx = y_1
 * r8  = y_2
 * r9  = A
 *
 * Fused single pass over A, row by row:
 *   for i in 0..n-1:
 *       acc = 0
 *       s   = y_2[i]
 *       for j in 0..n-1:
 *           acc   += A[i][j] * y_1[j]
 *           x2[j] += A[i][j] * s
 *       x1[i] += acc
 */
mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    movq    %rdi, %r10              /* r10 = n                        */
    movq    %r9,  %r11              /* r11 = A row pointer, advances  */
    xorq    %rbx, %rbx              /* rbx = i                        */

    movq    %r10, %r12
    andq    $-4,  %r12              /* r12 = n & ~3 : vector trip cnt */

.Lrow:
    /* broadcast y_2[i] into ymm3 */
    vbroadcastsd (%r8,%rbx,8), %ymm3

    vxorpd  %ymm0, %ymm0, %ymm0     /* acc  (4 lanes)                 */
    xorq    %rax, %rax              /* j = 0                          */

    cmpq    $0, %r12
    je      .Ltail_setup

.Lvec:
    vmovupd (%r11,%rax,8), %ymm1    /* a = A[i][j .. j+3]             */
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm2   /* a * y_1[j..]             */
    vaddpd  %ymm2, %ymm0, %ymm0     /* acc += ...                     */

    vmulpd  %ymm3, %ymm1, %ymm1     /* a * y_2[i]                     */
    vaddpd  (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)    /* x2[j..] += ...                 */

    addq    $4, %rax
    cmpq    %r12, %rax
    jb      .Lvec

.Ltail_setup:
    /* horizontal sum of ymm0 -> xmm0 (scalar) */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    cmpq    %r10, %rax
    jae     .Lrow_store

.Ltail:
    vmovsd  (%r11,%rax,8), %xmm1    /* a = A[i][j]                    */
    vmovsd  (%rcx,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0     /* acc += a * y_1[j]              */

    vmulsd  %xmm3, %xmm1, %xmm1     /* a * y_2[i]                     */
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)

    addq    $1, %rax
    cmpq    %r10, %rax
    jb      .Ltail

.Lrow_store:
    vaddsd  (%rsi,%rbx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rbx,8)    /* x1[i] += acc                   */

    leaq    (%r11,%r10,8), %r11     /* A += n                         */
    addq    $1, %rbx
    cmpq    %r10, %rbx
    jb      .Lrow

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Ldone:
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
