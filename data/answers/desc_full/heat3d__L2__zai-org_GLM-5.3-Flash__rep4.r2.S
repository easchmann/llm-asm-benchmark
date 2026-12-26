/*  void heat3d(long tsteps, long n, double *A, double *B)
 *
 *  Explicit 3-D heat stencil, tsteps iterations.  Each step computes
 *  B from A and then A from B, touching only interior points
 *  1 <= i,j,k <= n-2.  Boundary values of both arrays never change.
 *
 *  B[i][j][k] = A[i][j][k]
 *             + 0.125 * ( (A[i+1][j][k] - 2A + A[i-1][j][k])
 *                       + (A[i][j+1][k] - 2A + A[i][j-1][k])
 *                       + (A[i][j][k+1] - 2A + A[i][j][k-1]) )
 *
 *  Element (i,j,k) lives at byte offset (i*n+j)*n*8 + k*8.
 *  The k direction is vectorized with AVX (4 doubles per vector);
 *  a scalar remainder loop handles k-tails of 1..3 elements.
 *  GNU as / AT&T syntax, System V AMD64, Linux.
 */

    .text
    .globl  heat3d
    .p2align 4

/* ---------------------------------------------------------------
 * STENCIL src, dst
 * Computes dst interior = stencil(src interior).
 * Clobbers: rax,rcx,rdx,r8-r11, xmm/ymm.  Uses fixed values set up
 * by heat3d: %rsi = n, %rbx = 8n, %rbp = 8n^2, %r14 = -8n,
 * %r15 = -8n^2, %ymm5 = 0.125.
 *
 * Pointer-walk invariant:
 *   - macro entry:  rax/r11 -> (1,0,0)
 *   - loop 1 (i):   header adds 1 j-row -> (i,1,0)
 *   - loop 2 (j):   header adds 1 k     -> (i,j,1), processes k=1..n-2,
 *                   then adds 1 k -> (i,j+1,0)
 *   - after loop 2: add 1 j-row -> (i+1,0,0)
 *   - loop 1 header wraps it to (i+1,1,0) on the next iteration.
 * --------------------------------------------------------------- */
.macro STENCIL src, dst
    /* rdx = number of k elements handled by the vector loop:
       vec = (n-2) & ~3                                                */
    mov     %rsi, %rdx
    sub     $2, %rdx
    and     $-4, %rdx

    /* r9 = interior count in i direction = n-2                        */
    mov     %rsi, %r9
    sub     $2, %r9

    /* running source pointer -> element (1,0,0)                        */
    mov     \src, %rax
    add     %rbp, %rax
    /* running destination pointer -> element (1,0,0)                   */
    mov     \dst, %r11
    add     %rbp, %r11

1:  /* ---- i loop: rax -> (i,1,0) ---- */
    add     %rbx, %rax
    add     %rbx, %r11
    mov     %rsi, %r10
    sub     $2, %r10              /* r10 = j counter = n-2            */

2:  /* ---- j loop ---- */
    add     $8, %rax              /* rax -> (i,j,1)                   */
    add     $8, %r11
    lea     (%rax,%rdx,8), %r8    /* r8 = end of vectorized k range   */
    cmp     %r8, %rax
    jae     3f

4:  /* ---- vectorized k loop: 4 interior points at a time ---- */
    vmovupd (%rax), %ymm0         /* c    = A[i][j][k..k+3]           */
    vaddpd  %ymm0, %ymm0, %ymm4   /* 2c                                */
    vmovupd (%rax,%r15), %ymm1    /* A[i-1][j][k..]                    */
    vmovupd (%rax,%rbp), %ymm2    /* A[i+1][j][k..]                    */
    vsubpd  %ymm4, %ymm1, %ymm1   /* up - 2c                           */
    vaddpd  %ymm2, %ymm1, %ymm1   /* D_i                               */
    vmovupd (%rax,%r14), %ymm2    /* A[i][j-1][k..]                    */
    vmovupd (%rax,%rbx), %ymm3    /* A[i][j+1][k..]                    */
    vsubpd  %ymm4, %ymm2, %ymm2   /* jm - 2c                           */
    vaddpd  %ymm3, %ymm2, %ymm2   /* D_j                               */
    vaddpd  %ymm2, %ymm1, %ymm1   /* D_i + D_j                         */
    vmovupd -8(%rax), %ymm2       /* A[i][j][k-1..]                    */
    vmovupd 8(%rax), %ymm3        /* A[i][j][k+1..]                    */
    vsubpd  %ymm4, %ymm2, %ymm2   /* km - 2c                           */
    vaddpd  %ymm3, %ymm2, %ymm2   /* D_k                               */
    vaddpd  %ymm2, %ymm1, %ymm1   /* D_i + D_j + D_k                   */
    vmulpd  %ymm5, %ymm1, %ymm1   /* * 0.125                           */
    vaddpd  %ymm0, %ymm1, %ymm0   /* c + 0.125 * sum                   */
    vmovupd %ymm0, (%r11)
    add     $32, %rax
    add     $32, %r11
    cmp     %r8, %rax
    jb      4b

3:  /* ---- scalar tail: up to 3 remaining interior points ---- */
    mov     %rsi, %rcx
    sub     $2, %rcx
    and     $3, %rcx              /* tail count = (n-2) & 3            */
    lea     (%rax,%rcx,8), %r8
    cmp     %r8, %rax
    jae     5f
6:
    vmovsd  (%rax), %xmm0         /* c                                 */
    vaddsd  %xmm0, %xmm0, %xmm4   /* 2c                                */
    vmovsd  (%rax,%r15), %xmm1    /* A[i-1][j][k]                      */
    vmovsd  (%rax,%rbp), %xmm2    /* A[i+1][j][k]                      */
    vsubsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1   /* D_i                               */
    vmovsd  (%rax,%r14), %xmm2    /* j-1                               */
    vmovsd  (%rax,%rbx), %xmm3    /* j+1                               */
    vsubsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2   /* D_j                               */
    vaddsd  %xmm2, %xmm1, %xmm1   /* D_i + D_j                         */
    vmovsd  -8(%rax), %xmm2       /* k-1                               */
    vmovsd  8(%rax), %xmm3        /* k+1                               */
    vsubsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2   /* D_k                               */
    vaddsd  %xmm2, %xmm1, %xmm1   /* D_i + D_j + D_k                   */
    vmulsd  .Lc125(%rip), %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%r11)
    add     $8, %rax
    add     $8, %r11
    cmp     %r8, %rax
    jb      6b

5:  /* advance to start of next j row: (i,j,n-1) -> (i,j+1,0) */
    add     $8, %rax
    add     $8, %r11
    dec     %r10
    jnz     2b

    /* end of i row: rax/r11 -> (i,n-1,0); advance ONE j-row so that
       they point at (i,n,0) == (i+1,0,0); the i-loop header then
       steps to (i+1,1,0).                                             */
    add     %rbx, %rax
    add     %rbx, %r11
    dec     %r9
    jnz     1b
.endm

/* --------------------------------------------------------------- */
    .p2align 4
heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdx, %r12            /* r12 = A                           */
    mov     %rcx, %r13            /* r13 = B                           */

    mov     %rsi, %rbx
    shl     $3, %rbx              /* rbx = 8n      (j stride, bytes)   */
    mov     %rsi, %rbp
    imul    %rbx, %rbp            /* rbp = 8n^2    (i stride, bytes)   */
    mov     %rbx, %r14
    neg     %r14                  /* r14 = -8n                         */
    mov     %rbp, %r15
    neg     %r15                  /* r15 = -8n^2                       */

    /* Broadcast the 0.125 constant to all ymm lanes.  Must use a
       64-bit-memory broadcast (vbroadcastsd); vmovddup with a ymm
       destination would read 32 bytes and pick up garbage in the
       upper lanes of the 8-byte constant.                              */
    vbroadcastsd .Lc125(%rip), %ymm5   /* ymm5 = 0.125               */

.Lsteps:
    STENCIL %r12, %r13            /* B = stencil(A)                    */
    STENCIL %r13, %r12            /* A = stencil(B)                    */
    dec     %rdi
    jnz     .Lsteps

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .section .rodata
    .align 32
.Lc125: .double 0.125
