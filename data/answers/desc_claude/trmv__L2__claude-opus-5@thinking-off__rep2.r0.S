    .text
    .globl  trmv
    .type   trmv, @function

/* void trmv(long n, const double *L, const double *x, double *y)
 *   rdi = n
 *   rsi = L
 *   rdx = x
 *   rcx = y
 *
 * y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
 */
trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %rbp

    movq    %rdi, %r10
    shlq    $3, %r10              /* row stride in bytes = n*8 */

    xorq    %r8, %r8              /* i = 0 */
    xorq    %r9, %r9              /* byte offset of row i = i*n*8 */

.Lrow:
    leaq    (%rsi,%r9), %r11      /* prow = &L[i*n]        */
    leaq    1(%r8), %rbx          /* len  = i + 1          */

    vxorpd  %ymm0, %ymm0, %ymm0   /* acc0 */
    vxorpd  %ymm1, %ymm1, %ymm1   /* acc1 */

    movq    %rbx, %rbp
    andq    $-8, %rbp             /* n8 = len & ~7 : count for 8-wide loop */
    xorq    %rax, %rax            /* j = 0 */

    cmpq    %rbp, %rax
    jge     .Lvec4_pre

.Lvec8:
    vmovupd (%r11,%rax,8), %ymm2
    vmovupd 32(%r11,%rax,8), %ymm3
    vmulpd  (%rdx,%rax,8), %ymm2, %ymm2
    vmulpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %rax
    cmpq    %rbp, %rax
    jl      .Lvec8

.Lvec4_pre:
    vaddpd  %ymm1, %ymm0, %ymm0

    movq    %rbx, %rbp
    andq    $-4, %rbp             /* n4 = len & ~3 */
    cmpq    %rbp, %rax
    jge     .Lreduce

.Lvec4:
    vmovupd (%r11,%rax,8), %ymm2
    vmulpd  (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rbp, %rax
    jl      .Lvec4

.Lreduce:
    /* horizontal sum of ymm0 into xmm0 */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    /* scalar tail: j from rax to len-1 */
    cmpq    %rbx, %rax
    jge     .Lstore

.Ltail:
    vmovsd  (%r11,%rax,8), %xmm2
    vmulsd  (%rdx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %rbx, %rax
    jl      .Ltail

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)

    addq    $1, %r8
    addq    %r10, %r9
    cmpq    %rdi, %r8
    jl      .Lrow

    vzeroupper
    popq    %rbp
    popq    %rbx

.Ldone:
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
