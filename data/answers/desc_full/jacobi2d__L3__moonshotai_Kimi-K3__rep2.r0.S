/* jacobi2d.S - 2D Jacobi stencil, x86-64, System V ABI, AVX
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Per time step:
 *   B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
 *   A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j])
 * for interior 1 <= i, j <= n-2. Borders are never written.
 *
 * Register allocation inside the function:
 *   rbx = tsteps countdown        r12 = n
 *   r13 = A                       r14 = B
 *   r15 = n*8 (row byte stride)   ymm4 = broadcast 0.2
 * Per sweep: rax=i, rcx=j, rdi=n-1 (scalar/row bound), rdx=n-4 (vector bound),
 *   r9 = src row base, r10 = dst row base, r11 = src row above, rsi = src row below
 */

    .text

/* SWEEP src, dst : dst[interior] <- 0.2 * 5-point stencil of src */
    .macro SWEEP src, dst
    mov     $1, %rax                /* i = 1 */
    lea     -1(%r12), %rdi          /* n-1 */
    lea     -4(%r12), %rdx          /* n-4 */
.Lsweep_row\@:
    mov     %rax, %r9
    imul    %r12, %r9               /* i*n */
    lea     (%\src,%r9,8), %r9      /* &src[i][0] */
    mov     %r9, %r11
    sub     %r15, %r11              /* &src[i-1][0] */
    lea     (%r9,%r15), %rsi        /* &src[i+1][0] */
    mov     %r9, %r10
    sub     %\src, %r10
    add     %\dst, %r10             /* &dst[i][0] */

    mov     $1, %rcx                /* j = 1 */
    cmp     %rdx, %rcx
    jge     .Lsweep_tail\@

    /* vector loop: 4 doubles per iteration, valid while j+3 <= n-2 */
.Lsweep_vec\@:
    vmovupd (%r9,%rcx,8), %ymm0     /* centre A[i][j]      */
    vaddpd  -8(%r9,%rcx,8), %ymm0, %ymm0   /* + left  */
    vaddpd  8(%r9,%rcx,8), %ymm0, %ymm0    /* + right */
    vaddpd  (%r11,%rcx,8), %ymm0, %ymm0    /* + up    */
    vaddpd  (%rsi,%rcx,8), %ymm0, %ymm0    /* + down  */
    vmulpd  %ymm4, %ymm0, %ymm0     /* * 0.2 */
    vmovupd %ymm0, (%r10,%rcx,8)
    add     $4, %rcx
    cmp     %rdx, %rcx              /* continue while j < n-4 */
    jl      .Lsweep_vec\@

.Lsweep_tail\@:
    cmp     %rdi, %rcx
    jge     .Lsweep_rowdone\@
.Lsweep_scalar\@:                   /* scalar remainder, j <= n-2 */
    vmovsd  (%r9,%rcx,8), %xmm0
    vaddsd  -8(%r9,%rcx,8), %xmm0, %xmm0
    vaddsd  8(%r9,%rcx,8), %xmm0, %xmm0
    vaddsd  (%r11,%rcx,8), %xmm0, %xmm0
    vaddsd  (%rsi,%rcx,8), %xmm0, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rcx,8)
    inc     %rcx
    cmp     %rdi, %rcx              /* continue while j < n-1 */
    jl      .Lsweep_scalar\@

.Lsweep_rowdone\@:
    inc     %rax
    cmp     %rdi, %rax              /* rows while i < n-1 */
    jl      .Lsweep_row\@
    .endm

    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx              /* tsteps */
    mov     %rsi, %r12              /* n */
    mov     %rdx, %r13              /* A */
    mov     %rcx, %r14              /* B */
    lea     (,%rsi,8), %r15         /* row stride in bytes */

    vbroadcastsd .LCtwo_tenths(%rip), %ymm4   /* 0.2 */

.Ltime_loop:
    SWEEP   r13, r14                /* B <- stencil(A) */
    SWEEP   r14, r13                /* A <- stencil(B) */
    dec     %rbx
    jnz     .Ltime_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata.cst8,"aM",@progbits,8
    .align  8
.LCtwo_tenths:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
