/* trmm: B = alpha * A^T * B
 *   A: m x m unit lower triangular (only A[k][i] with k > i is read)
 *   B: m x n, overwritten in place; both row-major
 *
 * System V: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 */
    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12

    vbroadcastsd %xmm0, %ymm0          /* ymm0 = alpha in all 4 lanes */

    movq    %rsi, %r12
    andq    $-4, %r12                  /* r12 = n & -4 : vector limit */

    xorl    %r9d, %r9d                 /* r9  = i                      */
    movq    %rcx, %r8                  /* r8  = &B[i][0]               */

.Lrow_loop:
    /* set up pointers for k = i + 1 */
    leaq    1(%r9), %r11               /* r11 = k                      */
    leaq    (%r8,%rsi,8), %r10         /* r10 = &B[i+1][0]             */
    movq    %r9, %rax
    imulq   %rdi, %rax                 /* rax = i*m                    */
    leaq    (%rdx,%rax,8), %rax
    leaq    (%rax,%rdi,8), %rax        /* A + 8*(i+1)*m                */
    leaq    (%rax,%r9,8), %rax         /* rax = &A[i+1][i]             */

    cmpq    %rdi, %r11                 /* k < m ?                      */
    jae     .Lscale_row

.Lk_loop:
    vbroadcastsd (%rax), %ymm2         /* ymm2 = A[k][i] in all lanes  */

    xorl    %ebx, %ebx                 /* j = 0                        */
.Lk_vec:
    cmpq    %r12, %rbx
    jae     .Lk_scalar
    vmovupd (%r10,%rbx,8), %ymm3       /* B[k][j..j+3]                 */
    vmulpd  %ymm2, %ymm3, %ymm3        /* A[k][i] * B[k][j..j+3]       */
    vaddpd  (%r8,%rbx,8), %ymm3, %ymm4 /* + B[i][j..j+3]               */
    vmovupd %ymm4, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     .Lk_vec

.Lk_scalar:
    cmpq    %rsi, %rbx
    jae     .Lk_next
    vmovsd  (%r10,%rbx,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%r8,%rbx,8), %xmm3, %xmm4
    vmovsd  %xmm4, (%r8,%rbx,8)
    incq    %rbx
    jmp     .Lk_scalar

.Lk_next:
    incq    %r11
    leaq    (%r10,%rsi,8), %r10        /* &B[k][0]  -> &B[k+1][0]      */
    leaq    (%rax,%rdi,8), %rax        /* &A[k][i]  -> &A[k+1][i]      */
    cmpq    %rdi, %r11
    jb      .Lk_loop

.Lscale_row:                            /* B[i][*] *= alpha             */
    xorl    %ebx, %ebx
.Lscale_vec:
    cmpq    %r12, %rbx
    jae     .Lscale_scalar
    vmulpd  (%r8,%rbx,8), %ymm0, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     .Lscale_vec

.Lscale_scalar:
    cmpq    %rsi, %rbx
    jae     .Lrow_next
    vmulsd  (%r8,%rbx,8), %xmm0, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    incq    %rbx
    jmp     .Lscale_scalar

.Lrow_next:
    incq    %r9
    leaq    (%r8,%rsi,8), %r8          /* advance to next row of B     */
    cmpq    %rdi, %r9
    jb      .Lrow_loop

    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size   trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
