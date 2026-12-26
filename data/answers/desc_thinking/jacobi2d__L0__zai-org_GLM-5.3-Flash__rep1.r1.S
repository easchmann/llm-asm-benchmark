/*
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64 calling convention:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 *
 * Clobbers only caller-saved regs plus rbx/rbp/r12-r15 (saved/restored).
 * Uses AVX/AVX2 (no AVX-512). The per-element floating-point operation
 * order exactly matches the scalar C reference:
 *   (((s_center + s_left) + s_right) + s_down) + s_up) * 0.2
 * so results are bit-identical to the naive C code.
 *
 * Register allocation:
 *   rbx = row pitch in bytes (n * 8)
 *   rbp = tsteps counter
 *   r12 = A
 *   r13 = B
 *   r14 = m = n - 2 (number of interior rows/cols)
 * Inside STENCIL_PHASE:
 *   rax = ptr to center     ( S + i*n + j )
 *   r8  = ptr to left       ( center - 1 )
 *   r9  = ptr to right      ( center + 1 )
 *   r10 = ptr to down-row   ( center + n )
 *   r11 = ptr to up-row     ( center - n )
 *   rsi = ptr to destination( D + i*n + j )
 *   rdx = vector iteration count, rcx = scalar tail count
 *   rdi = remaining row count
 *   ymm15 = broadcast 0.2
 */

    .text
    .align 16

/* STENCIL_PHASE S, D :
 *   for i in 1..n-2, for j in 1..n-2:
 *     D[i*n+j] = 0.2 * (S[i*n+j] + S[i*n+j-1] + S[i*n+j+1]
 *                       + S[(i+1)*n+j] + S[(i-1)*n+j])
 * S and D are register names without the leading '%'.
 * Requires: rbx = pitch, r14 = m.  Only touches rax, rcx, rdx, rsi, rdi,
 * r8-r11 and xmm0/ymm0/ymm15.
 */
.macro STENCIL_PHASE S, D
    mov     %r14, %rdi                      /* row loop counter (m rows) */
    lea     8(%\S,%rbx), %rax               /* pC = S + 1*n + 1          */
    lea     -8(%rax), %r8                   /* pL                        */
    lea     8(%rax), %r9                    /* pR                        */
    lea     (%rax,%rbx), %r10               /* pD = pC + pitch           */
    mov     %rax, %r11
    sub     %rbx, %r11                      /* pU = pC - pitch           */
    lea     8(%\D,%rbx), %rsi               /* pDst = D + 1*n + 1        */

.Lrow\@:
    mov     %r14, %rcx                      /* tail count = m & 3        */
    mov     %r14, %rdx                      /* vector count = m >> 2     */
    and     $3, %rcx
    shr     $2, %rdx
    test    %rdx, %rdx
    je      .Ltail\@

    .p2align 4
.Lvec\@:
    vmovupd (%rax), %ymm0                   /* center  x4                */
    vaddpd  (%r8), %ymm0, %ymm0             /* + left                    */
    vaddpd  (%r9), %ymm0, %ymm0             /* + right                   */
    vaddpd  (%r10), %ymm0, %ymm0            /* + down                    */
    vaddpd  (%r11), %ymm0, %ymm0            /* + up                      */
    vmulpd  %ymm15, %ymm0, %ymm0            /* * 0.2                     */
    vmovupd %ymm0, (%rsi)
    add     $32, %rax
    add     $32, %r8
    add     $32, %r9
    add     $32, %r10
    add     $32, %r11
    add     $32, %rsi
    dec     %rdx
    jnz     .Lvec\@

.Ltail\@:
    test    %rcx, %rcx
    je      .Lnext\@

.Lsc\@:
    vmovsd  (%rax), %xmm0                   /* center                    */
    vaddsd  (%r8), %xmm0, %xmm0             /* + left                    */
    vaddsd  (%r9), %xmm0, %xmm0             /* + right                   */
    vaddsd  (%r10), %xmm0, %xmm0            /* + down                    */
    vaddsd  (%r11), %xmm0, %xmm0            /* + up                      */
    vmulsd  %xmm15, %xmm0, %xmm0            /* * 0.2                     */
    vmovsd  %xmm0, (%rsi)
    add     $8, %rax
    add     $8, %r8
    add     $8, %r9
    add     $8, %r10
    add     $8, %r11
    add     $8, %rsi
    dec     %rcx
    jnz     .Lsc\@

.Lnext\@:
    add     %rbx, %rax                      /* advance all pointers to   */
    add     %rbx, %r8                       /* the next interior row     */
    add     %rbx, %r9
    add     %rbx, %r10
    add     %rbx, %r11
    add     %rbx, %rsi
    dec     %rdi
    jnz     .Lrow\@
.endm

    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rsi, %rbx
    shl     $3, %rbx                        /* pitch = n * sizeof(double) */
    lea     -2(%rsi), %r14                  /* m = n - 2                  */
    mov     %rdx, %r12                      /* A                          */
    mov     %rcx, %r13                      /* B                          */
    mov     %rdi, %rbp                      /* tsteps                     */

    vmovsd  .LC0(%rip), %xmm15              /* 0.2                        */
    vbroadcastsd %xmm15, %ymm15

.Ltloop:
    STENCil_dummy = 0                       /* (no-op, keeps as clean)    */
    STENCIL_PHASE r12, r13                  /* B = stencil(A)             */
    STENCIL_PHASE r13, r12                  /* A = stencil(B)             */
    dec     %rbp
    jnz     .Ltloop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   jacobi2d, . - jacobi2d

    .section .rodata
    .align  16
.LC0:
    .double 0.2
