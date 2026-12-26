/*
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B.
 *
 * Per time step t:
 *   B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[(i+1)][j] + A[(i-1)][j])
 *   A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[(i+1)][j] + B[(i-1)][j])
 * for 1 <= i, j <= n-2 only (borders of both arrays untouched).
 *
 * Callee-saved registers used (all saved/restored): rbx, r12-r15.
 *   rbx = m    = n - 2  (interior width/height)
 *   r12 = A
 *   r13 = B
 *   r14 = pitch = n * 8
 *   r15 = tsteps
 *   ymm15 = broadcast 0.2
 *
 * Row pointers are recomputed from the base at the top of every row
 * (no accumulating pointer drift across rows).
 */

    .text
    .align  16

/*
 * STENCIL src, dst, l:
 *   dst[i*n+j] = 0.2 * (src[i*n+j] + src[i*n+j-1] + src[i*n+j+1]
 *                       + src[(i+1)*n+j] + src[(i-1)*n+j])
 *   for 1 <= i, j <= n - 2.
 * Requires: rbx = m, r14 = pitch, %ymm15 = 0.2.
 * Clobbers: rax, rcx, rdx, rsi, rdi, r8-r11, %ymm0.
 * src/dst are passed as e.g. %r12; l is a unique label suffix.
 */
.macro  STENCIL src, dst, l
    mov     $1, %rdi                        /* i = 1                       */
.Lrow_\l:
    mov     %rdi, %r8
    imul    %r14, %r8                       /* r8 = i * pitch              */
    lea     8(%r8, \src), %rax              /* center = &src[i*n+1]        */
    lea     8(%r8, \dst), %rsi              /* dstptr = &dst[i*n+1]        */
    lea     -8(%rax), %r9                   /* left   = center - 8         */
    lea     8(%rax), %r10                   /* right  = center + 8         */
    lea     (%rax, %r14), %r11              /* down   = center + pitch     */
    sub     %r14, %r8                       /* r8 = (i-1) * pitch          */
    lea     8(%r8), %r8                     /* up     = &src[(i-1)*n+1]    */

    mov     %rbx, %rcx                      /* scalar tail count = m & 3   */
    mov     %rbx, %rdx                      /* vector count      = m >> 2  */
    and     $3, %rcx
    shr     $2, %rdx
    je      .Ltail_\l

    .p2align 4
.Lvec_\l:
    vmovupd (%rax), %ymm0                   /* center  x4                  */
    vaddpd  (%r9), %ymm0, %ymm0             /* + left                      */
    vaddpd  (%r10), %ymm0, %ymm0            /* + right                     */
    vaddpd  (%r11), %ymm0, %ymm0            /* + down                      */
    vaddpd  (%r8), %ymm0, %ymm0             /* + up                        */
    vmulpd  %ymm15, %ymm0, %ymm0            /* * 0.2                       */
    vmovupd %ymm0, (%rsi)
    add     $32, %rax
    add     $32, %r9
    add     $32, %r10
    add     $32, %r11
    add     $32, %r8
    add     $32, %rsi
    dec     %rdx
    jnz     .Lvec_\l

.Ltail_\l:
    test    %rcx, %rcx
    je      .Lrowend_\l

.Lsc_\l:
    vmovsd  (%rax), %xmm0                   /* center                      */
    vaddsd  (%r9), %xmm0, %xmm0             /* + left                      */
    vaddsd  (%r10), %xmm0, %xmm0            /* + right                     */
    vaddsd  (%r11), %xmm0, %xmm0            /* + down                      */
    vaddsd  (%r8), %xmm0, %xmm0             /* + up                        */
    vmulsd  %xmm15, %xmm0, %xmm0            /* * 0.2                       */
    vmovsd  %xmm0, (%rsi)
    add     $8, %rax
    add     $8, %r9
    add     $8, %r10
    add     $8, %r11
    add     $8, %r8
    add     $8, %rsi
    dec     %rcx
    jnz     .Lsc_\l

.Lrowend_\l:
    inc     %rdi
    cmp     %rbx, %rdi
    jle     .Lrow_\l
.endm

    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rsi, %r14
    shl     $3, %r14                        /* pitch = n * sizeof(double)  */
    lea     -2(%rsi), %rbx                  /* m = n - 2                   */
    mov     %rdx, %r12                      /* A                           */
    mov     %rcx, %r13                      /* B                           */
    mov     %rdi, %r15                      /* tsteps                      */

    vbroadcastsd .LC0(%rip), %ymm15         /* ymm15 = 0.2 in all lanes    */

.Ltloop:
    STENCIL %r12, %r13, 1                   /* B = stencil(A)              */
    STENCIL %r13, %r12, 2                   /* A = stencil(B)              */
    dec     %r15
    jnz     .Ltloop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   jacobi2d, . - jacobi2d

    .section .rodata
    .align  16
.LC0:
    .double 0.2
