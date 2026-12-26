/* heat3d: explicit 3-D 7-point heat stencil, tsteps double updates.
 * void heat3d(long tsteps, long n, double *A, double *B)
 * System V AMD64, GNU as, AT&T syntax. Uses AVX only (no AVX-512).
 *
 * Per time step:
 *   B[i][j][k] = A[i][j][k] + 0.125*D_i(A) + 0.125*D_j(A) + 0.125*D_k(A)
 *   A[i][j][k] = B[i][j][k] + 0.125*D_i(B) + 0.125*D_j(B) + 0.125*D_k(B)
 * for interior points 1 <= i,j,k <= n-2. Boundaries never written.
 *
 * Register map (per PASS):
 *   r8  = src array           r9  = dst array
 *   r10 = n                   r11 = tsteps
 *   r14 = 8*n     (row stride)   r15 = 8*n*n (plane stride)
 *   r12 = i counter           r13 = j counter
 *   rsi = &src[i][j][1]       rdi = &dst[i][j][1]   (advance with k)
 *   rbx = &src[i+1][j][1]     rbp = &src[i-1][j][1]
 *   rax = &src[i][j-1][1]     rdx = &src[i][j+1][1]
 *   rcx = loop counters
 *   ymm15/xmm15 = 0.125
 */
    .text
    .globl heat3d
    .type  heat3d,@function

/* PASS src, dst:
 *   dst[i][j][k] = src[i][j][k]
 *       + 0.125*(src[i+1][j][k] - 2*src[i][j][k] + src[i-1][j][k])
 *       + 0.125*(src[i][j+1][k] - 2*src[i][j][k] + src[i][j-1][k])
 *       + 0.125*(src[i][j][k+1] - 2*src[i][j][k] + src[i][j][k-1])
 * for 1 <= i,j,k <= n-2.  Clobbers rax,rcx,rdx,rsi,rdi,rbx,rbp,r12-r15,
 * ymm0-4, ymm15.  Leaves r8-r11, r10, n intact.
 */
.macro PASS src, dst
    mov  %r10, %rax
    imul %r10, %rax
    mov  %rax, %r15
    shl  $3, %r15              /* r15 = 8*n*n : plane stride */
    mov  %r10, %r14
    shl  $3, %r14              /* r14 = 8*n   : row stride */
    vbroadcastsd .Lc125(%rip), %ymm15

    mov  $1, %r12              /* i = 1 */
.Li_\@:
    mov  $1, %r13              /* j = 1 */
.Lj_\@:
    /* rcx = byte offset of element (i, j, 0) */
    mov  %r12, %rcx
    imul %r10, %rcx            /* i*n */
    add  %r13, %rcx            /* i*n + j */
    imul %r10, %rcx            /* (i*n + j)*n */
    shl  $3, %rcx              /* *8 bytes */

    lea  (\src,%rcx), %rsi     /* &src[i][j][0] */
    lea  (\dst,%rcx), %rdi     /* &dst[i][j][0] */
    add  $8, %rsi              /* &src[i][j][1] (first interior k) */
    add  $8, %rdi              /* &dst[i][j][1] */
    mov  %rsi, %rax
    add  %r15, %rax
    mov  %rax, %rbx            /* rbx = &src[i+1][j][1] */
    mov  %rsi, %rax
    sub  %r15, %rax
    mov  %rax, %rbp            /* rbp = &src[i-1][j][1] */
    mov  %rsi, %rax
    add  %r14, %rax
    mov  %rax, %rdx            /* rdx = &src[i][j+1][1] */
    mov  %rsi, %rax
    sub  %r14, %rax            /* rax = &src[i][j-1][1] */

    /* ---- k vector loop: 4 doubles per iteration, k = 1..4*blk ---- */
    lea  -2(%r10), %rcx
    shr  $2, %rcx              /* number of full 4-blocks */
    test %rcx, %rcx
    jz   .Lkt_\@
.Lkv_\@:
    vaddpd %ymm3, %ymm3, %ymm1             /* 2*center */
    vmovupd (%rbx), %ymm0                  /* src[i+1][j][k..k+3] */
    vsubpd %ymm1, %ymm0, %ymm0
    vmovupd (%rbp), %ymm2                  /* src[i-1][j][k..k+3] */
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0            /* t_i */
    vmovupd (%rdx), %ymm2                  /* src[i][j+1][k..k+3] */
    vsubpd %ymm1, %ymm2, %ymm2
    vmovupd (%rax), %ymm4                  /* src[i][j-1][k..k+3] */
    vaddpd %ymm4, %ymm2, %ymm2
    vmulpd %ymm15, %ymm2, %ymm2            /* t_j */
    vaddpd %ymm2, %ymm0, %ymm0
    vmovupd 8(%rsi), %ymm2                 /* src[i][j][k+1..k+4] */
    vsubpd %ymm1, %ymm2, %ymm2
    vmovupd -8(%rsi), %ymm4                /* src[i][j][k-1..k+2] */
    vaddpd %ymm4, %ymm2, %ymm2
    vmulpd %ymm15, %ymm2, %ymm2            /* t_k */
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0             /* + center */
    vmovupd %ymm0, (%rdi)
    add  $32, %rsi
    add  $32, %rdi
    add  $32, %rbx
    add  $32, %rbp
    add  $32, %rax
    add  $32, %rdx
    dec  %rcx
    jnz  .Lkv_\@

    /* ---- k scalar remainder: (n-2) & 3 elements ---- */
.Lkt_\@:
    lea  -2(%r10), %rcx
    and  $3, %rcx
    jz   .Ljn_\@
.Lks_\@:
    vaddpd %xmm3, %xmm3, %xmm1             /* 2*center (low lane) */
    movsd (%rbx), %xmm0                    /* src[i+1][j][k] */
    subsd %xmm1, %xmm0
    addsd (%rbp), %xmm0                    /* + src[i-1][j][k] */
    mulsd %xmm15, %xmm0
    movsd (%rdx), %xmm2                    /* src[i][j+1][k] */
    subsd %xmm1, %xmm2
    addsd (%rax), %xmm2                    /* + src[i][j-1][k] */
    mulsd %xmm15, %xmm2
    addsd %xmm2, %xmm0
    movsd 8(%rsi), %xmm2                   /* src[i][j][k+1] */
    subsd %xmm1, %xmm2
    addsd -8(%rsi), %xmm2                  /* + src[i][j][k-1] */
    mulsd %xmm15, %xmm2
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0                     /* + center */
    movsd %xmm0, (%rdi)
    add  $8, %rsi
    add  $8, %rdi
    add  $8, %rbx
    add  $8, %rbp
    add  $8, %rax
    add  $8, %rdx
    dec  %rcx
    jnz  .Lks_\@

.Ljn_\@:
    inc  %r13
    lea  -1(%r10), %rcx
    cmp  %rcx, %r13
    jl   .Lj_\@
    inc  %r12
    cmp  %rcx, %r12
    jl   .Li_\@
.endm

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r11            /* tsteps */
    mov  %rsi, %r10            /* n */
    mov  %rdx, %r8             /* A */
    mov  %rcx, %r9             /* B */

.Lstep:
    PASS %r8, %r9              /* B = stencil(A) */
    PASS %r9, %r8              /* A = stencil(B) */
    dec  %r11
    jnz  .Lstep

    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.Lc125:
    .double 0.125
