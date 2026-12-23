/* heat3d: 3D 7-point Jacobi-style stencil, x86-64 / AVX
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * element (i,j,k) of X is at X[(i*n + j)*n + k]
 */

    .text
    .globl heat3d
    .type   heat3d, @function

/* ---- stack frame (64 bytes) -------------------------------------------
 *   0(%rsp) : remaining tsteps
 *   8(%rsp) : remaining phases of current tstep (2 -> 1)
 *  16(%rsp) : n
 *  24(%rsp) : src pointer
 *  32(%rsp) : dst pointer
 *  40(%rsp) : src pointer of current i-plane, element (i,1,0)
 *  48(%rsp) : dst pointer of current i-plane, element (i,1,0)
 *  56(%rsp) : unused
 * ----------------------------------------------------------------------
 * register use inside the sweep:
 *   r8  = j stride in bytes  (n*8)
 *   r9  = i stride in bytes  (n*n*8)
 *   r10 = &src(i,j,0)      r11 = &dst(i,j,0)
 *   rsi = &src(i+1,j,0)    rdi = &src(i-1,j,0)
 *   rbx = &src(i,j+1,0)    r12 = &src(i,j-1,0)
 *   rax = byte offset of k   rcx = remaining k count
 *   r13 = remaining i count  r14 = remaining j count
 *   ymm15 = broadcast 0.125
 */

heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp

    mov     %rdi, 0(%rsp)           /* tsteps */
    mov     %rsi, 16(%rsp)          /* n      */
    mov     %rdx, 24(%rsp)          /* src = A */
    mov     %rcx, 32(%rsp)          /* dst = B */

    cmp     $3, %rsi
    jl      .Lepi                   /* nothing interior to do */

    mov     %rsi, %r8
    shl     $3, %r8                 /* j stride = n*8        */
    mov     %r8, %r9
    imul    %rsi, %r9               /* i stride = n*n*8      */

    vbroadcastsd .LC125(%rip), %ymm15

/* ======================= time step loop =============================== */
.Ltstep:
    movq    $2, 8(%rsp)             /* two sweeps per time step */

.Lphase:
    mov     24(%rsp), %rax          /* src */
    mov     32(%rsp), %rdx          /* dst */
    lea     (%rax,%r9), %r10        /* src + i stride   (i = 1) */
    add     %r8, %r10               /*     + j stride   (j = 1) */
    mov     %r10, 40(%rsp)
    lea     (%rdx,%r9), %r11
    add     %r8, %r11
    mov     %r11, 48(%rsp)

    mov     16(%rsp), %r13
    sub     $2, %r13                /* i count = n-2 */

/* ------------------------------ i loop -------------------------------- */
.Liloop:
    mov     40(%rsp), %r10
    mov     48(%rsp), %r11
    mov     16(%rsp), %r14
    sub     $2, %r14                /* j count = n-2 */

/* ------------------------------ j loop -------------------------------- */
.Ljloop:
    lea     (%r10,%r9), %rsi        /* i+1 row */
    mov     %r10, %rdi
    sub     %r9, %rdi               /* i-1 row */
    lea     (%r10,%r8), %rbx        /* j+1 row */
    mov     %r10, %r12
    sub     %r8, %r12               /* j-1 row */

    mov     16(%rsp), %rcx
    sub     $2, %rcx                /* k count = n-2 */
    mov     $8, %rax                /* byte offset of k = 1 */

    cmp     $4, %rcx
    jl      .Lktail

/* ---------------- vector k loop: 4 doubles per iteration -------------- */
    .p2align 4
.Lk4:
    vmovupd (%r10,%rax), %ymm0              /* a = A[i][j][k]      */
    vaddpd  %ymm0, %ymm0, %ymm1             /* 2*a                 */

    vmovupd (%rsi,%rax), %ymm2              /* A[i+1][j][k]        */
    vsubpd  %ymm1, %ymm2, %ymm2             /*  - 2a               */
    vaddpd  (%rdi,%rax), %ymm2, %ymm2       /*  + A[i-1][j][k]     */
    vmulpd  %ymm15, %ymm2, %ymm2            /*  * 0.125            */
    vaddpd  %ymm2, %ymm0, %ymm4             /* a + ...             */

    vmovupd (%rbx,%rax), %ymm2              /* A[i][j+1][k]        */
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r12,%rax), %ymm2, %ymm2       /*  + A[i][j-1][k]     */
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4

    vmovupd 8(%r10,%rax), %ymm2             /* A[i][j][k+1]        */
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  -8(%r10,%rax), %ymm2, %ymm2     /*  + A[i][j][k-1]     */
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4

    vmovupd %ymm4, (%r11,%rax)

    add     $32, %rax
    sub     $4, %rcx
    cmp     $4, %rcx
    jge     .Lk4

.Lktail:
    test    %rcx, %rcx
    jz      .Lkdone

/* ---------------- scalar remainder (1..3 elements) -------------------- */
    .p2align 4
.Lk1:
    vmovsd  (%r10,%rax), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1

    vmovsd  (%rsi,%rax), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rdi,%rax), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm4

    vmovsd  (%rbx,%rax), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r12,%rax), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4

    vmovsd  8(%r10,%rax), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  -8(%r10,%rax), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4

    vmovsd  %xmm4, (%r11,%rax)

    add     $8, %rax
    dec     %rcx
    jnz     .Lk1

.Lkdone:
    add     %r8, %r10               /* next j */
    add     %r8, %r11
    dec     %r14
    jnz     .Ljloop

    mov     40(%rsp), %rax          /* next i plane */
    add     %r9, %rax
    mov     %rax, 40(%rsp)
    mov     48(%rsp), %rax
    add     %r9, %rax
    mov     %rax, 48(%rsp)
    dec     %r13
    jnz     .Liloop

    /* swap src and dst for the second sweep */
    mov     24(%rsp), %rax
    mov     32(%rsp), %rdx
    mov     %rdx, 24(%rsp)
    mov     %rax, 32(%rsp)

    decq    8(%rsp)
    jnz     .Lphase

    decq    0(%rsp)
    jnz     .Ltstep

.Lepi:
    vzeroupper
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   heat3d, .-heat3d

    .section .rodata
    .align  8
.LC125:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
