/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * tsteps steps of:
 *   B = A + 0.125*(laplacian of A)   (interior only: 1<=i,j,k<=n-2)
 *   A = B + 0.125*(laplacian of B)   (interior only)
 *
 * Layout: (i,j,k) -> (i*n+j)*n+k, n^3 doubles per array.
 * Boundary elements are never written.
 *
 * SysV AMD64 ABI: rdi=tsteps, rsi=n, rdx=A, rcx=B
 * No other functions are called except our own internal helper.
 */

    .text
    .globl heat3d
    .type heat3d,@function

heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    cmpq    $3, %rsi
    jl      .Lh3d_done
    cmpq    $1, %rdi
    jl      .Lh3d_done

    movq    %rsi, %r15          /* r15 = n, kept live across calls */
    movq    %rdi, %rbp          /* rbp = tsteps counter, kept live across calls */
    movq    %rdx, %r13          /* r13 = A pointer, kept live across calls */
    movq    %rcx, %r14          /* r14 = B pointer, kept live across calls */

.Lh3d_tloop:
    testq   %rbp, %rbp
    jle     .Lh3d_done

    movq    %r13, %rdi           /* src = A */
    movq    %r14, %rsi           /* dst = B */
    movq    %r15, %rdx           /* n */
    call    heat3d_sweep_once

    movq    %r14, %rdi           /* src = B */
    movq    %r13, %rsi           /* dst = A */
    movq    %r15, %rdx           /* n */
    call    heat3d_sweep_once

    decq    %rbp
    jmp     .Lh3d_tloop

.Lh3d_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size heat3d, .-heat3d

/*
 * heat3d_sweep_once(src=rdi, dst=rsi, n=rdx)
 *
 * For all 1<=i,j,k<=n-2:
 *   dst[i,j,k] = src[i,j,k]
 *              + 0.125*( src[i+1,j,k] + src[i-1,j,k]
 *                      + src[i,j+1,k] + src[i,j-1,k]
 *                      + src[i,j,k+1] + src[i,j,k-1]
 *                      - 6*src[i,j,k] )
 *
 * This is a leaf routine (calls nothing). It saves/restores every
 * general-purpose register it uses beyond the SysV-caller-saved set,
 * so the caller's rbp/r13/r14/r15 (and r12 in heat3d, unused here)
 * remain intact across the call.
 *
 * Register usage inside:
 *   r8  = src base pointer
 *   r9  = dst base pointer
 *   r10 = n
 *   r11 = n-2 (inclusive upper bound for i,j,k)
 *   rbx = stride_i in bytes (n*n*8)
 *   r12 = stride_j in bytes (n*8)
 *   rcx = i (outer loop)
 *   rdx = j (middle loop)
 *   rax = k (inner loop) / scratch
 *   rsi = current row pointer in src: &src[i][j][0]
 *   rdi = current row pointer in dst: &dst[i][j][0]
 *   r13 = &src[i+1][j][0]  (row pointer, i+1)
 *   r14 = &src[i-1][j][0]  (row pointer, i-1)
 *   r15 = scratch pointer for j+1/j-1 row address computation
 */
    .type heat3d_sweep_once,@function
heat3d_sweep_once:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %r8             /* src base */
    movq    %rsi, %r9             /* dst base */
    movq    %rdx, %r10            /* n */

    movq    %r10, %r11
    subq    $2, %r11              /* n-2 */

    movq    %r10, %rbx
    imulq   %r10, %rbx
    shlq    $3, %rbx              /* stride_i bytes = n*n*8 */

    movq    %r10, %r12
    shlq    $3, %r12              /* stride_j bytes = n*8 */

    vbroadcastsd .Lc0125(%rip), %ymm15   /* 0.125 x4 */
    vmovsd       .Lc0125(%rip), %xmm14   /* 0.125 scalar */
    vbroadcastsd .Lc6(%rip), %ymm13      /* 6.0 x4 */
    vmovsd       .Lc6(%rip), %xmm12      /* 6.0 scalar */

    movq    $1, %rcx               /* i = 1 */
.Lsw_i:
    cmpq    %r11, %rcx
    jg      .Lsw_ret

    movq    $1, %rdx               /* j = 1 */
.Lsw_j:
    cmpq    %r11, %rdx
    jg      .Lsw_i_next

    /* element offset of (i,j,0): (i*n+j)*n */
    movq    %rcx, %rax
    imulq   %r10, %rax
    addq    %rdx, %rax
    imulq   %r10, %rax

    leaq    (%r8,%rax,8), %rsi     /* &src[i][j][0] */
    leaq    (%r9,%rax,8), %rdi     /* &dst[i][j][0] */
    leaq    (%rsi,%rbx), %r13      /* &src[i+1][j][0] */
    movq    %rsi, %r14
    subq    %rbx, %r14             /* &src[i-1][j][0] */

    movq    $1, %rax               /* k = 1 */

.Lsw_k_vec:
    movq    %rax, %rbp
    addq    $3, %rbp
    cmpq    %r11, %rbp
    jg      .Lsw_k_scalar

    vmovupd        (%rsi,%rax,8), %ymm0        /* center */
    vmovupd        (%r13,%rax,8), %ymm1        /* i+1 */
    vmovupd        (%r14,%rax,8), %ymm2        /* i-1 */

    leaq    (%rsi,%r12), %r15                  /* &src[i][j+1][0] */
    vmovupd        (%r15,%rax,8), %ymm3        /* j+1 */
    movq    %rsi, %r15
    subq    %r12, %r15                         /* &src[i][j-1][0] */
    vmovupd        (%r15,%rax,8), %ymm4        /* j-1 */

    leaq    (%rsi,%rax,8), %r15                /* &src[i][j][k] */
    vmovupd        8(%r15), %ymm5              /* k+1 */
    vmovupd        -8(%r15), %ymm6             /* k-1 */

    vaddpd  %ymm1, %ymm2, %ymm7
    vaddpd  %ymm3, %ymm4, %ymm8
    vaddpd  %ymm5, %ymm6, %ymm9
    vaddpd  %ymm8, %ymm7, %ymm7                 /* ymm7 = (i+1+i-1)+(j+1+j-1) */
    vaddpd  %ymm9, %ymm7, %ymm7                 /* ymm7 = sum of 6 neighbors */
    vmulpd  %ymm13, %ymm0, %ymm8                /* ymm8 = 6*center */
    vsubpd  %ymm8, %ymm7, %ymm7                 /* ymm7 = neighbors - 6*center */
    vmulpd  %ymm15, %ymm7, %ymm7                /* ymm7 *= 0.125 */
    vaddpd  %ymm0, %ymm7, %ymm7                 /* ymm7 = center + 0.125*(...) */

    leaq    (%rdi,%rax,8), %r15
    vmovupd %ymm7, (%r15)

    addq    $4, %rax
    jmp     .Lsw_k_vec

.Lsw_k_scalar:
    cmpq    %r11, %rax
    jg      .Lsw_j_next

    vmovsd         (%rsi,%rax,8), %xmm0         /* center */
    vmovsd         (%r13,%rax,8), %xmm1         /* i+1 */
    vmovsd         (%r14,%rax,8), %xmm2         /* i-1 */

    leaq    (%rsi,%r12), %r15
    vmovsd         (%r15,%rax,8), %xmm3         /* j+1 */
    movq    %rsi, %r15
    subq    %r12, %r15
    vmovsd         (%r15,%rax,8), %xmm4         /* j-1 */

    leaq    (%rsi,%rax,8), %r15
    vmovsd         8(%r15), %xmm5               /* k+1 */
    vmovsd         -8(%r15), %xmm6              /* k-1 */

    vaddsd  %xmm1, %xmm2, %xmm7
    vaddsd  %xmm3, %xmm4, %xmm8
    vaddsd  %xmm5, %xmm6, %xmm9
    vaddsd  %xmm8, %xmm7, %xmm7
    vaddsd  %xmm9, %xmm7, %xmm7
    vmulsd  %xmm12, %xmm0, %xmm8
    vsubsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm14, %xmm7, %xmm7
    vaddsd  %xmm0, %xmm7, %xmm7

    leaq    (%rdi,%rax,8), %r15
    vmovsd  %xmm7, (%r15)

    incq    %rax
    jmp     .Lsw_k_scalar

.Lsw_j_next:
    incq    %rdx
    jmp     .Lsw_j

.Lsw_i_next:
    incq    %rcx
    jmp     .Lsw_i

.Lsw_ret:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size heat3d_sweep_once, .-heat3d_sweep_once

    .section .rodata
    .align 8
.Lc0125:
    .double 0.125
.Lc6:
    .double 6.0
