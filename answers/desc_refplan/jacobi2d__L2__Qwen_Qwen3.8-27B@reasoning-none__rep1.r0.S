    .text
    .globl jacobi2d
    .type  jacobi2d, @function

    .section .rodata
    .align 32
L0_2:
    .quad 0.2
    .quad 0.2
    .quad 0.2
    .quad 0.2

    .section .text

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Entry: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    shlq    $1, %rdi                     /* rdi = 2 * tsteps (half-steps) */
    leaq    (, %rsi, 8), %r13           /* r13 = 8n */
    leaq    -2(%rsi), %r14              /* r14 = n-2 */
    movq    %r14, %r15                   /* r15 = n-2 */
    andq    $-4, %r15                    /* r15 = (n-2) & -4 */
    addq    $1, %r15                     /* r15 = 1 + (n-2 & -4), vector j bound */

    vmovupd L0_2(%rip), %ymm15           /* ymm15 = 0.2 broadcast */

.Lhalf:
    testq   %rdi, %rdi
    je      .Ldone

    /* rdx = source, rcx = dest */
    movq    $1, %r12                    /* r12 = i = 1 */

.Lrow:
    cmpq    %r14, %r12
    jg      .Lrowdone

    /* rax = i * 8n */
    movq    %r12, %rax
    imulq   %r13, %rax

    /* rbx  = src row i-1 = rdx + (i-1)*8n */
    leaq    (%rdx, %rax), %rbx
    subq    %r13, %rbx

    /* r11  = src row i   = rdx + i*8n */
    leaq    (%rdx, %rax), %r11

    /* r10  = src row i+1 = rdx + (i+1)*8n */
    leaq    (%rdx, %rax), %r10
    addq    %r13, %r10

    /* r8   = dst row i   = rcx + i*8n */
    leaq    (%rcx, %rax), %r8

    movq    $1, %r9                      /* r9 = j = 1 */

.Lvec:
    cmpq    %r15, %r9
    jge     .Lscal

    /* Load 5 AVX vectors */
    vmovupd (%r11, %r9, 8), %ymm0       /* src[i][j..j+3] */
    vmovupd -8(%r11, %r9, 8), %ymm1     /* src[i][j-1..j+2] */
    vmovupd 8(%r11, %r9, 8), %ymm2      /* src[i][j+1..j+4] */
    vmovupd (%rbx, %r9, 8), %ymm3       /* src[i-1][j..j+3] */
    vmovupd (%r10, %r9, 8), %ymm4       /* src[i+1][j..j+3] */

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0

    vmovupd %ymm0, (%r8, %r9, 8)

    addq    $4, %r9
    jmp     .Lvec

.Lscal:
    cmpq    %r14, %r9
    jg      .Lrownxt

    movq    %r9, %rax
    imulq   $8, %rax

    vmovsd  (%r11, %rax), %xmm0
    vmovsd  -8(%r11, %rax), %xmm1
    vmovsd  8(%r11, %rax), %xmm2
    vmovsd  (%rbx, %rax), %xmm3
    vmovsd  (%r10, %rax), %xmm4

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0

    vmovsd  %xmm0, (%r8, %rax)

    addq    $1, %r9
    jmp     .Lscal

.Lrownxt:
    addq    $1, %r12
    jmp     .Lrow

.Lrowdone:
    /* Swap rdx and rcx */
    xchgq   %rdx, %rcx

    decq    %rdi
    jmp     .Lhalf

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d
