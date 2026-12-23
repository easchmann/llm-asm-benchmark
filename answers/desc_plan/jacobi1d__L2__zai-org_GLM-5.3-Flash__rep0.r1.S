/* jacobi1d.S — 3-point Jacobi stencil, two passes per time step.
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 * SysV x86-64, GNU assembler, AT&T syntax. AVX (256-bit) + SSE2 scalar tail.
 * No AVX-512. No external calls.
 */

    .text
    .globl jacobi1d

/* ---------------------------------------------------------------
 * Macro DO_PASS SRC, DST
 * One stencil pass: for interior j = 1 .. n-2,
 *   DST[j] = (SRC[j-1] + SRC[j] + SRC[j+1]) * (1.0/3.0)
 * SRC and DST are register operands holding byte base addresses.
 * Clobbers rax, r8, r9, r10 and xmm/ymm0-3. Preserves r13 (m) and SRC/DST.
 * Reads reach SRC[0 .. n-1]; writes touch only DST[1 .. n-2], never DST[0]
 * nor DST[n-1].
 * --------------------------------------------------------------- */
    .macro DO_PASS SRC, DST
    mov    %r13, %r10
    shr    $2, %r10              /* cv = m >> 2, full 4-lane chunks      */
    mov    %r13, %rax
    and    $3, %rax              /* rem = m & 3, scalar tail count       */
    mov    \SRC, %r8             /* read pointer starts at SRC[0]        */
    mov    \DST, %r9
    add    $8, %r9               /* write pointer starts at DST[1]       */

    /* ymm3 = {1/3, 1/3, 1/3, 1/3}: broadcast the 8-byte constant.
     * (A vmulpd with a memory operand would read 32 bytes from .LC0,
     *  but only 8 bytes are defined there -> garbage. Must broadcast.) */
    vmovddup .LC0(%rip), %ymm3

    test   %r10, %r10
    jz     9f
.Lvec\@:
    vmovupd (%r8), %ymm0         /* SRC[4i .. 4i+3]   */
    vmovupd 8(%r8), %ymm1        /* SRC[4i+1 .. 4i+4] */
    vmovupd 16(%r8), %ymm2       /* SRC[4i+2 .. 4i+5] */
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0   /* lane k: SRC[4i+k] + SRC[4i+k+1] + SRC[4i+k+2] */
    vmulpd %ymm3, %ymm0, %ymm0   /* * (1/3) */
    vmovupd %ymm0, (%r9)         /* store to DST[1+4i .. 1+4i+3] */
    add    $32, %r8
    add    $32, %r9
    dec    %r10
    jnz    .Lvec\@
9:
    test   %rax, %rax
    jz     11f
.Lscl\@:
    movsd  (%r8), %xmm0          /* SRC[j-1] */
    movsd  8(%r8), %xmm1         /* SRC[j]   */
    movsd  16(%r8), %xmm2        /* SRC[j+1] */
    addsd  %xmm1, %xmm0
    addsd  %xmm2, %xmm0
    vmulsd %xmm3, %xmm0, %xmm0   /* * (1/3) */
    movsd  %xmm0, (%r9)          /* DST[j]   */
    add    $8, %r8
    add    $8, %r9
    dec    %rax
    jnz    .Lscl\@
11:
    .endm

/* ---------------------------------------------------------------
 * jacobi1d
 * Entry: rdi = tsteps, rsi = n, rdx = A, rcx = B
 * Callee-saved: rbx, r12, r13, r14 (pushed/popped).
 * rdx and rcx (A and B bases) are preserved for the whole function.
 * --------------------------------------------------------------- */
jacobi1d:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14

    mov    %rdi, %rbx            /* rbx = tsteps (outer loop counter) */
    mov    %rsi, %r12            /* r12 = n                            */

.Louter:
    mov    %r12, %r13
    sub    $2, %r13              /* r13 = m = n - 2, interior count    */
    jle    .Lskip                /* defensive guard; n >= 3 guarantees m >= 1 */

    /* Pass 1: read A (original values), write B[1 .. n-2] */
    DO_PASS %rdx, %rcx

    /* Pass 2: read B (fresh interior + original boundaries), write A[1 .. n-2] */
    DO_PASS %rcx, %rdx

.Lskip:
    dec    %rbx
    jnz    .Louter

    vzeroupper
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .section .rodata
    .align 32
.LC0:
    .quad 0x3FD5555555555555      /* 1.0 / 3.0 */
