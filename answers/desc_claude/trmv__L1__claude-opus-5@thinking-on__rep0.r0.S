/* trmv: y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = L, rdx = x, rcx = y
 *
 * Only the lower triangle (j <= i) of L is ever touched.
 * Uses AVX (vmulpd/vaddpd only, no FMA, no AVX-512).
 */

    .text
    .globl  trmv
    .type   trmv, @function
    .align  16
trmv:
    testq   %rdi, %rdi
    jle     .Lret                   /* n < 1 : nothing to do */

    pushq   %rbx
    pushq   %r12

    movq    %rdi, %r8               /* n                      */
    movq    %rsi, %r9               /* row = L (byte pointer) */
    xorl    %r10d, %r10d            /* i = 0                  */
    leaq    0(,%r8,8), %r11         /* row stride in bytes    */

    .align  16
.Lrow:
    leaq    1(%r10), %rbx           /* m = i+1 elements in this row */

    vxorpd  %xmm0, %xmm0, %xmm0     /* acc0 (zeroes full ymm0) */
    vxorpd  %xmm1, %xmm1, %xmm1     /* acc1 */
    vxorpd  %xmm2, %xmm2, %xmm2     /* acc2 */
    vxorpd  %xmm3, %xmm3, %xmm3     /* acc3 */

    xorl    %eax, %eax              /* k = 0 */

    movq    %rbx, %r12
    andq    $-16, %r12              /* m rounded down to multiple of 16 */
    testq   %r12, %r12
    je      .Ltail4

    .align  16
.Lloop16:
    vmovupd   (%r9,%rax,8), %ymm4
    vmovupd 32(%r9,%rax,8), %ymm5
    vmovupd 64(%r9,%rax,8), %ymm6
    vmovupd 96(%r9,%rax,8), %ymm7
    vmulpd    (%rdx,%rax,8), %ymm4, %ymm4
    vmulpd  32(%rdx,%rax,8), %ymm5, %ymm5
    vmulpd  64(%rdx,%rax,8), %ymm6, %ymm6
    vmulpd  96(%rdx,%rax,8), %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $16, %rax
    cmpq    %r12, %rax
    jb      .Lloop16

.Ltail4:
    movq    %rbx, %r12
    andq    $-4, %r12               /* m rounded down to multiple of 4 */
    cmpq    %r12, %rax
    jae     .Lhsum

    .align  16
.Lloop4:
    vmovupd (%r9,%rax,8), %ymm4
    vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %r12, %rax
    jb      .Lloop4

.Lhsum:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0 = partial scalar sum */

    cmpq    %rbx, %rax
    jae     .Lstore

    .align  16
.Lloopr:                            /* 0..3 leftover elements */
    vmovsd  (%r9,%rax,8), %xmm4
    vmulsd  (%rdx,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %rbx, %rax
    jb      .Lloopr

.Lstore:
    vmovsd  %xmm0, (%rcx,%r10,8)

    addq    %r11, %r9               /* row += n*8 */
    addq    $1, %r10                /* ++i        */
    cmpq    %r8, %r10
    jb      .Lrow

    vzeroupper
    popq    %r12
    popq    %rbx
.Lret:
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
