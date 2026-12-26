/* gemm: C = alpha * A * B + beta * C
 * A: ni x nk row-major, B: nk x nj row-major, C: ni x nj row-major
 *
 * System V AMD64 ABI:
 *   rdi = ni, rsi = nj, rdx = nk
 *   xmm0 = alpha, xmm1 = beta
 *   rcx = C, r8 = A, r9 = B
 */

    .globl gemm
    .type  gemm, @function
    .text

gemm:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    sub  $0x38, %rsp

    mov  %rdi, %rbx          /* rbx = ni */
    mov  %rsi, %r12          /* r12 = nj */
    mov  %rdx, %r13          /* r13 = nk */
    mov  %rcx, %r14          /* r14 = C */
    mov  %r8,  %r15          /* r15 = A */
    mov  %r9,  0x20(%rsp)    /* B */

    mov  %r13, %rax
    shl  $3, %rax
    mov  %rax, 0x28(%rsp)    /* nk*8 = A row stride */

    mov  %r12, %rax
    shl  $3, %rax
    mov  %rax, 0x30(%rsp)    /* nj*8 = B row stride and C row stride */

    vbroadcastsd %xmm0, %ymm14   /* alpha broadcast */
    vbroadcastsd %xmm1, %ymm15   /* beta broadcast */

    mov  %r15, %r8           /* r8  = A row pointer for current i */
    mov  %r14, %r11          /* r11 = C row pointer for current i */
    mov  %rbx, %rbp          /* rbp = i counter */

.Lrow_i:
    mov  0x20(%rsp), %r10    /* r10 = &B[0][j] (starts at B[0][0]) */
    mov  %r11, %r9           /* r9  = &C[i][0] */
    mov  %r12, %rsi          /* rsi = j counter */

.Lcol_j:
    xorpd %xmm0, %xmm0       /* acc = 0.0 */
    mov  %r8,  %rdx          /* rdx = &A[i][0] */
    mov  %r10, %rdi          /* rdi = &B[k][j] (starts at B[0][j]) */
    mov  %r13, %rax          /* rax = k counter */

.Lk_loop:
    vmovsd   (%rdx), %xmm1
    vmovsd   (%rdi), %xmm2
    vmulsd   %xmm2, %xmm1, %xmm3
    vaddsd   %xmm3, %xmm0, %xmm0

    add  $8, %rdx
    add  0x30(%rsp), %rdi
    dec  %rax
    jg   .Lk_loop

    /* C[i][j] = alpha * acc + beta * C[i][j] */
    vmovsd       (%r9), %xmm4
    vmulsd       %xmm14, %xmm0, %xmm0
    vfmadd231sd  %xmm15, %xmm4, %xmm0
    vmovsd       %xmm0, (%r9)

    add  $8, %r10
    add  $8, %r9
    dec  %rsi
    jg   .Lcol_j

    add  0x28(%rsp), %r8
    add  0x30(%rsp), %r11
    dec  %rbp
    jg   .Lrow_i

    vzeroupper

    add  $0x38, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

    .size gemm, .-gemm
