/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Memory layout: element (i,j,k) is at index ((i*n + j)*n + k), so k is the
 * fastest moving index (contiguous!) and the elements of a (i,j) line are
 * contiguous in memory.
 *
 * For every interior point (1 <= i,j,k <= n-2):
 *
 *   dst(i,j,k) = src(i,j,k)
 *              + 0.125 * (src(i,j,k-1) - 2*src(i,j,k) + src(i,j,k+1))
 *              + 0.125 * (src(i,j-1,k) - 2*src(i,j,k) + src(i,j+1,k))
 *              + 0.125 * (src(i-1,j,k) - 2*src(i,j,k) + src(i+1,j,k));
 *
 * Every time step performs this sweep once with (A -> B) and once with
 * (B -> A); boundary elements are never written.
 *
 * The k direction is contiguous, so the sweep is vectorised with AVX
 * (4 doubles per ymm) plus a scalar remainder loop.
 */

    .text
    .p2align 4
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp

    /* stack usage: 0(%rsp) = source base, 8(%rsp) = destination base,
                     16(%rsp) = pass counter (2 sweeps per time step)  */
    movq    %rdx, 0(%rsp)           /* A */
    movq    %rcx, 8(%rsp)           /* B */

    /* constants: ymm13 = 0.125 x 4,  ymm14 = 2.0 x 4
       (low lane is reused by the scalar tail)                          */
    movabs  $0x3fc0000000000000, %rax     /* 0.125 */
    vmovq   %rax, %xmm13
    vbroadcastsd %xmm13, %ymm13
    movabs  $0x4000000000000000, %rax     /* 2.0   */
    vmovq   %rax, %xmm14
    vbroadcastsd %xmm14, %ymm14

    /* strides (in bytes) and n */
    movq    %rsi, %r15              /* n                 */
    leaq    (,%r15,8), %r14         /* jstride = 8*n     */
    imulq   %r15, %r14, %r13        /* istride = 8*n*n   */

    testq   %rdi, %rdi
    jle     .Lexit

    .p2align 4
.Ltloop:
    movl    $2, 16(%rsp)            /* two sweeps per time step */
.Lploop:
    movq    $1, %rsi                /* i = 1 */
.Liloop:
    movq    $1, %rax                /* j = 1 */

    .p2align 4
.Ljloop:
    /* byte offset of element (i,j,0) = ((i*n + j)*n)*8 */
    movq    %rsi, %rdx
    imulq   %r15, %rdx              /* i*n            */
    addq    %rax, %rdx              /* i*n + j        */
    imulq   %r15, %rdx              /* (i*n + j)*n    */
    shlq    $3, %rdx                /* * 8 bytes      */

    movq    0(%rsp), %rcx           /* source base      */
    movq    8(%rsp), %rbp           /* destination base */
    leaq    8(%rcx,%rdx), %r8       /* &src[i][j][1]    */
    leaq    8(%rbp,%rdx), %rbp      /* &dst[i][j][1]    */
    movq    %r8, %r9
    subq    %r13, %r9               /* &src[i-1][j][1]  */
    leaq    (%r8,%r13), %rbx        /* &src[i+1][j][1]  */
    movq    %r8, %r10
    subq    %r14, %r10              /* &src[i][j-1][1]  */
    leaq    (%r8,%r14), %r11        /* &src[i][j+1][1]  */

    /* vectorised part: 4 k-values per iteration */
    xorq    %rcx, %rcx              /* running byte offset      */
    movq    %r15, %rdx
    subq    $2, %rdx                /* n-2 elements per line    */
    andq    $-4, %rdx               /* full groups of 4         */
    shlq    $3, %rdx                /* limit in bytes           */
    testq   %rdx, %rdx
    je      .Lvecdone

    .p2align 4
.Lvec:
    vmovupd (%r8,%rcx), %ymm0       /* cur  : k..k+3   */
    vmovupd -8(%r8,%rcx), %ymm1     /* k-1  : k-1..k+2 */
    vmovupd  8(%r8,%rcx), %ymm2     /* k+1  : k+1..k+4 */
    vmovupd (%r10,%rcx), %ymm3      /* j-1              */
    vmovupd (%r11,%rcx), %ymm4      /* j+1              */
    vmovupd (%r9,%rcx), %ymm5       /* i-1              */
    vmovupd (%rbx,%rcx), %ymm6      /* i+1              */

    vmulpd  %ymm14, %ymm0, %ymm7    /* 2*cur            */
    vsubpd  %ymm7, %ymm1, %ymm1     /* (k-1) - 2*cur    */
    vsubpd  %ymm7, %ymm3, %ymm3     /* (j-1) - 2*cur    */
    vsubpd  %ymm7, %ymm5, %ymm5     /* (i-1) - 2*cur    */
    vaddpd  %ymm2, %ymm1, %ymm1     /* + (k+1)          */
    vaddpd  %ymm4, %ymm3, %ymm3     /* + (j+1)          */
    vaddpd  %ymm6, %ymm5, %ymm5     /* + (i+1)          */
    vmulpd  %ymm13, %ymm1, %ymm1    /* * 0.125          */
    vmulpd  %ymm13, %ymm3, %ymm3
    vmulpd  %ymm13, %ymm5, %ymm5
    vaddpd  %ymm1, %ymm0, %ymm0     /* cur + t_k        */
    vaddpd  %ymm3, %ymm0, %ymm0     /*      + t_j       */
    vaddpd  %ymm5, %ymm0, %ymm0     /*      + t_i       */
    vmovupd %ymm0, (%rbp,%rcx)

    addq    $32, %rcx
    cmpq    %rdx, %rcx
    jb      .Lvec

.Lvecdone:
    /* scalar remainder: k = vec_elements+1 .. n-2 */
    movq    %r15, %rdx
    subq    $2, %rdx
    shlq    $3, %rdx                /* end byte offset           */
    cmpq    %rdx, %rcx
    jae     .Llineend

    .p2align 4
.Lsc:
    vmovsd  (%r8,%rcx), %xmm0
    vmovsd  -8(%r8,%rcx), %xmm1
    vmovsd   8(%r8,%rcx), %xmm2
    vmovsd  (%r10,%rcx), %xmm3
    vmovsd  (%r11,%rcx), %xmm4
    vmovsd  (%r9,%rcx), %xmm5
    vmovsd  (%rbx,%rcx), %xmm6

    vmulsd  %xmm14, %xmm0, %xmm7    /* 2*cur  */
    vsubsd  %xmm7, %xmm1, %xmm1
    vsubsd  %xmm7, %xmm3, %xmm3
    vsubsd  %xmm7, %xmm5, %xmm5
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm13, %xmm1, %xmm1    /* * 0.125 */
    vmulsd  %xmm13, %xmm3, %xmm3
    vmulsd  %xmm13, %xmm5, %xmm5
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%rcx)

    addq    $8, %rcx
    cmpq    %rdx, %rcx
    jb      .Lsc

.Llineend:
    incq    %rax                    /* next j */
    leaq    -2(%r15), %rcx
    cmpq    %rcx, %rax
    jle     .Ljloop

    incq    %rsi                    /* next i */
    leaq    -2(%r15), %rcx
    cmpq    %rcx, %rsi
    jle     .Liloop

    /* sweep finished: swap source and destination for the next pass */
    movq    0(%rsp), %rcx
    movq    8(%rsp), %rdx
    movq    %rdx, 0(%rsp)
    movq    %rcx, 8(%rsp)
    decl    16(%rsp)
    jnz     .Lploop

    decq    %rdi                    /* next time step */
    jnz     .Ltloop

.Lexit:
    vzeroupper
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %rbp
    popq    %rbx
    ret
    .size   heat3d, .-heat3d

    .section .note.GNU-stack,"",@progbits
