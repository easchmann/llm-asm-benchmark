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
 *   rbx = m    = n - 2        (interior width/height)
 *   r12 = A
 *   r13 = B
 *   r14 = pitch = n * 8
 *   r15 = tsteps
 *   ymm15 = broadcast 0.2 (built purely in registers, no .rodata reference)
 *
 * Only the five interior row pointers and one destination row pointer are
 * used; they are recomputed from the base pointers at the top of every row,
 * so no pointer drift can accumulate across rows, and every access is
 * provably in bounds for any n >= 3.
 */

    .text
    .align  16

/*
 * STENCIL s, d, id:
 *   d[i*n+j] = 0.2 * (s[i*n+j] + s[i*n+j-1] + s[i*n+j+1]
 *                     + s[(i+1)*n+j] + s[(i-1)*n+j])
 *   for 1 <= i, j <= n - 2.
 * Requires: rbx = m, r14 = pitch, %ymm15 = 0.2.
 * Clobbers: rax, rcx, rdx, rsi, rdi, r8-r11, %xmm0/%ymm0 (all caller-saved).
 */
.macro  STENCIL s, d, id
    mov     $1, %rax                        /* i = 1                        */
.Lrow_\id:
    mov     %rax, %rcx
    imul    %r14, %rcx                      /* rax-derived: i * pitch       */
    lea     8(%rcx, \s), %rsi               /* center = &s[i*n+1]           */
    lea     -8(%rsi), %rdi                  /* left   = center - 8          */
    lea     8(%rsi), %r8                    /* right  = center + 8          */
    lea     (%rsi, %r14), %r9               /* down   = center + pitch      */
    mov     %rsi, %r10
    sub     %r14, %r10                      /* up     = center - pitch      */
    lea     8(%rcx, \d), %r11               /* dstptr = &d[i*n+1]           */

    mov     %rbx, %rcx                      /* vector iterations = m >> 2   */
    mov     %rbx, %rdx                      /* scalar tail        = m & 3   */
    shr     $2, %rcx
    and     $3, %rdx
    test    %rcx, %rcx
    je      .Ltail_\id

    .p2align 4
.Lvec_\id:
    vmovupd (%rsi), %ymm0                   /* center  x4                   */
    vaddpd  (%rdi), %ymm0, %ymm0            /* + left                       */
    vaddpd  (%r8), %ymm0, %ymm0             /* + right                      */
    vaddpd  (%r10), %ymm0, %ymm0            /* + up                         */
    vaddpd  (%r9), %ymm0, %ymm0             /* + down                       */
    vmulpd  %ymm15, %ymm0, %ymm0            /* * 0.2                        */
    vmovupd %ymm0, (%r11)
    add     $32, %rsi
    add     $32, %rdi
    add     $32, %r8
    add     $32, %r10
    add     $32, %r9
    add     $32, %r11
    dec     %rcx
    jnz     .Lvec_\id

.Ltail_\id:
    test    %rdx, %rdx
    je      .Lrowend_\id

.Lsc_\id:
    vmovsd  (%rsi), %xmm0                   /* center                       */
    vaddsd  (%rdi), %xmm0, %xmm0            /* + left                       */
    vaddsd  (%r8), %xmm0, %xmm0             /* + right                      */
    vaddsd  (%r10), %xmm0, %xmm0            /* + up                         */
    vaddsd  (%r9), %xmm0, %xmm0             /* + down                       */
    vmulsd  %xmm15, %xmm0, %xmm0            /* * 0.2                        */
    vmovsd  %xmm0, (%r11)
    add     $8, %rsi
    add     $8, %rdi
    add     $8, %r8
    add     $8, %r10
    add     $8, %r9
    add     $8, %r11
    dec     %rdx
    jnz     .Lsc_\id

.Lrowend_\id:
    inc     %rax
    cmp     %rbx, %rax
    jle     .Lrow_\id
.endm

    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    /* endbr64 (emitted as raw bytes so it assembles on any binutils and
       keeps indirect-call control-flow enforcement happy) */
    .byte   0xf3, 0x0f, 0x1e, 0xfa

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r15                      /* tsteps                       */
    mov     %rsi, %r14
    shl     $3, %r14                        /* pitch = n * sizeof(double)   */
    lea     -2(%rsi), %rbx                  /* m = n - 2                    */
    mov     %rdx, %r12                      /* A                            */
    mov     %rcx, %r13                      /* B                            */

    /* Build ymm15 = 0.2 in all lanes without any memory operand:
       double 0.2 has bit pattern 0x3FC999999999999A.                     */
    movabs  $0x3fc999999999999a, %rax
    vmovq   %rax, %xmm0                     /* xmm0 = 0.2 in low lane       */
    vpermilpd $0, %xmm0, %xmm0              /* xmm0 = {0.2, 0.2}            */
    vinsertf128 $1, %xmm0, %ymm0, %ymm15    /* ymm15 = {0.2, 0.2, 0.2, 0.2} */

.Ltloop:
    STENCIL %r12, %r13, S1                  /* B = stencil(A)               */
    STENCIL %r13, %r12, S2                  /* A = stencil(B)               */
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
