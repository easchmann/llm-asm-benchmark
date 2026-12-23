/* void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * SysV x86-64: tsteps=%rdi, n=%rsi, A=%rdx, B=%rcx
 *
 * Each timestep performs two identical sweeps:
 *   sweep 1: B = 5-point-stencil(A)
 *   sweep 2: A = 5-point-stencil(B)
 * The sweep body is factored into the GAS macro PASS(sbase, dbase),
 * instantiated twice with the src/dst base pointers swapped.
 * Interior 1 <= i,j <= n-2 only; boundary values of both arrays untouched.
 * AVX (256-bit) main loop, 4 doubles/iteration, scalar remainder loop.
 * All accesses use vmovupd/vmovsd -> no alignment assumptions.
 * Additions done in the exact left-to-right order of the C expression,
 * separate multiply by 0.2 (no FMA) -> bit-identical to scalar reference.
 */

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

/* PASS sbase, dbase:
 *   for i = 1 .. n-2:
 *     for j = 1 .. n-2:
 *       dst[i*n+j] = 0.2 * (src[i*n+j] + src[i*n+j-1] + src[i*n+j+1]
 *                           + src[(i+1)*n+j] + src[(i-1)*n+j])
 *
 * Moving cursors:
 *   rdi = src row-start cursor (SRC + 8*i*n)
 *   r15 = dst row-start cursor (DST + 8*i*n)
 *   r14 = remaining interior rows
 *   rdx = &src[i*n+j]        (center; W/E are [rdx-8]/[rdx+8])
 *   r8  = &src[(i-1)*n+j]    (north)
 *   r9  = &src[(i+1)*n+j]    (south)
 *   r10 = &dst[i*n+j]
 *   r11 = vector-iteration count (m / 4)
 *   rax = byte stride 8n (recomputed every row); later tail count (m & 3)
 * Scratch vectors: ymm1..ymm5; constant 0.2 in ymm6 (low lane = xmm6).
 */
.macro PASS sbase, dbase
    mov     \sbase, %rdi
    mov     \dbase, %r15
    mov     %rbp, %r14
    sub     $2, %r14            /* rows = n - 2 */
    jle     .Lskip\@            /* n <= 2 (defensive): sweep is empty */
.Lrow_loop\@:
    mov     %rbp, %rax
    shl     $3, %rax            /* rax = 8*n bytes -- recomputed every row,
                                   since the tail code below clobbers rax */
    add     %rax, %rdi          /* advance to row i (first row i = 1) */
    add     %rax, %r15
    mov     %rdi, %rdx
    add     $8, %rdx            /* &src[i*n + 1] */
    mov     %rdx, %r9
    add     %rax, %r9           /* south: &src[(i+1)*n + 1] */
    mov     %rdx, %r8
    sub     %rax, %r8           /* north: &src[(i-1)*n + 1] */
    mov     %r15, %r10
    add     $8, %r10            /* &dst[i*n + 1] */

    mov     %rbp, %r11
    sub     $2, %r11            /* m = n - 2 */
    shr     $2, %r11            /* v = m >> 2 (m >= 1 here) */
    test    %r11, %r11
    jz      .Ltail\@
.Lvec\@:
    vmovupd (%rdx), %ymm1       /* C */
    vmovupd 8(%rdx), %ymm2      /* E */
    vmovupd -8(%rdx), %ymm3     /* W */
    vmovupd (%r8), %ymm4        /* N */
    vmovupd (%r9), %ymm5        /* S */
    vaddpd  %ymm3, %ymm1, %ymm1 /* C + W */
    vaddpd  %ymm2, %ymm1, %ymm1 /* + E */
    vaddpd  %ymm5, %ymm1, %ymm1 /* + S */
    vaddpd  %ymm4, %ymm1, %ymm1 /* + N */
    vmulpd  %ymm6, %ymm1, %ymm1 /* * 0.2 */
    vmovupd %ymm1, (%r10)
    add     $32, %rdx
    add     $32, %r8
    add     $32, %r9
    add     $32, %r10
    dec     %r11
    jnz     .Lvec\@

.Ltail\@:
    mov     %rbp, %rax
    sub     $2, %rax            /* m */
    and     $3, %rax            /* tail = m & 3 */
    test    %rax, %rax
    jz      .Lnext_row\@
.Ltail_loop\@:
    vmovsd  (%rdx), %xmm1          /* C */
    vaddsd  -8(%rdx), %xmm1, %xmm1 /* + W */
    vaddsd  8(%rdx), %xmm1, %xmm1  /* + E */
    vaddsd  (%r9), %xmm1, %xmm1    /* + S */
    vaddsd  (%r8), %xmm1, %xmm1    /* + N */
    vmulsd  %xmm6, %xmm1, %xmm1    /* * 0.2 */
    vmovsd  %xmm1, (%r10)
    add     $8, %rdx
    add     $8, %r8
    add     $8, %r9
    add     $8, %r10
    dec     %rax
    jnz     .Ltail_loop\@
.Lnext_row\@:
    dec     %r14
    jnz     .Lrow_loop\@
.Lskip\@:
.endm

jacobi2d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx          /* tsteps */
    mov     %rsi, %rbp          /* n */
    mov     %rdx, %r12          /* A */
    mov     %rcx, %r13          /* B */

    vbroadcastsd .Lc02(%rip), %ymm6   /* ymm6 = 0.2 in every lane */

    jmp     .Ltime_test
.Ltime_body:
    PASS    %r12, %r13          /* B = stencil(A) */
    PASS    %r13, %r12          /* A = stencil(B) */
    dec     %rbx
.Ltime_test:
    test    %rbx, %rbx
    jnz     .Ltime_body         /* exactly tsteps iterations */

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
    .align  8
.Lc02:
    .double 0.2
