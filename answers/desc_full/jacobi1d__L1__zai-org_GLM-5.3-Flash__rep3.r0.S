/* jacobi1d: 5-point (3-point) Jacobi relaxation on a 1-D array, two passes
 * per time step:  B <- stencil(A), then A <- stencil(B).
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64: %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
 *
 * Only indices 1..n-2 of the destination are written; indices 0 and n-1
 * are untouched fixed boundaries.  Uses AVX (256-bit doubles), dividing
 * by 3.0 exactly like the scalar reference so results match bit-for-bit.
 */

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Keep A, B, n, tsteps in registers the kernel does not clobber. */
    mov     %rdx, %rbx          /* rbx = A */
    mov     %rcx, %r12          /* r12 = B */
    /* %rdi = remaining time steps, %rsi = n (both preserved by kernel) */

.Ltime_loop:
    /* pass 1: B <- stencil(A) */
    mov     %rbx, %r10          /* r10 = src */
    mov     %r12, %r11          /* r11 = dst */
    call    .Lkernel

    /* pass 2: A <- stencil(B) */
    mov     %r12, %r10          /* r10 = src */
    mov     %rbx, %r11          /* r11 = dst */
    call    .Lkernel

    dec     %rdi
    jnz     .Ltime_loop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

/*
 * .Lkernel: one relaxation pass.
 *   in:  r10 = src pointer, r11 = dst pointer, rsi = n
 *   out: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0 for i in 1..n-2
 *   clobbers: r10, r11, r13, r14, r15, rcx, ymm0-ymm3
 */
.Lkernel:
    mov     %rsi, %r13
    sub     $2, %r13            /* r13 = N = n - 2 (number of computed elems) */
    mov     %r13, %r14
    and     $3, %r14            /* r14 = head = N & 3 (scalar elements)      */
    mov     %r13, %r15
    sub     %r14, %r15
    shr     $2, %r15            /* r15 = number of AVX2 vector iterations    */

    vbroadcastsd .Lthree(%rip), %ymm3   /* ymm3 = 3.0,3.0,3.0,3.0 */

    /* ---------- scalar head: i = 1 .. head ---------- */
    test    %r14, %r14
    jz      .Lvec
    mov     $1, %rcx
.Lscalar:
    vmovsd  -8(%r10,%rcx,8), %xmm0          /* src[i-1] */
    vaddsd  (%r10,%rcx,8), %xmm0, %xmm0     /* + src[i] */
    vaddsd  8(%r10,%rcx,8), %xmm0, %xmm0    /* + src[i+1] */
    vdivsd  %xmm3, %xmm0, %xmm0             /* / 3.0  */
    vmovsd  %xmm0, (%r11,%rcx,8)
    inc     %rcx
    cmp     %r14, %rcx
    jle     .Lscalar

    /* ---------- vector body: 4 doubles per iteration ---------- */
.Lvec:
    test    %r15, %r15
    jz      .Lkdone
    lea     1(%r14), %rcx       /* handled indices start at head+1 */
.Lvloop:
    vmovupd -8(%r10,%rcx,8), %ymm0          /* src[i-1 .. i+2] */
    vaddpd  (%r10,%rcx,8), %ymm0, %ymm0     /* + src[i   .. i+3] */
    vaddpd  8(%r10,%rcx,8), %ymm0, %ymm0    /* + src[i+1 .. i+4] */
    vdivpd  %ymm3, %ymm0, %ymm0             /* / 3.0 */
    vmovupd %ymm0, (%r11,%rcx,8)            /* dst[i .. i+3] */
    add     $4, %rcx
    dec     %r15
    jnz     .Lvloop
.Lkdone:
    ret

    .section .rodata
    .align 8
.Lthree:
    .double 3.0
