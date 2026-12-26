/*
 * jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 * Uses AVX (256-bit) for the vector loop; no AVX-512.
 *
 * Per timestep:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
 * for i = 1 .. n-2, with both passes over the same source data.
 * Elements 0 and n-1 of both arrays are never written.
 *
 * Numerical note: the quotient is computed with true FP division
 * (vdivpd/vdivsd) so the result is bit-identical to a C reference
 * written as (... + ... + ...)/3.0.  (The plan's default multiply by
 * fl(1/3) could differ by 1 ulp from such a reference; division is the
 * exact-match choice, and the plan explicitly permits it.)
 *
 * Register usage:
 *   Callee-saved (saved/restored): rbx = n, r12 = current source base,
 *   r13 = current destination base.  Three pushes keep rsp 16-aligned.
 *   Caller-saved: rdi = timestep down-counter, rax = byte cursor
 *   (8*(i-1) relative to source base), rsi = full-vector count k,
 *   rcx = remainder scalar count m, r8 = limits, r11 = pass counter,
 *   ymm0-2 = data lanes, ymm15 = broadcast 3.0 constant.
 */

    .text
    .globl  jacobi1d
    .p2align 4
jacobi1d:
    /* Prologue */
    push    %rbx
    push    %r12
    push    %r13

    mov     %rsi, %rbx              /* rbx = n */
    mov     %rdx, %r12              /* r12 = A : source of pass 1 */
    mov     %rcx, %r13              /* r13 = B : destination of pass 1 */

    /* Build ymm15 = broadcast 3.0 (bits 0x4008000000000000) */
    movabs  $0x4008000000000000, %rax
    vmovq   %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15

.Ltimestep:
    /* Defensive guard: n < 3 -> no interior elements, leave arrays alone */
    cmp     $3, %rbx
    jb      .Lnext

    xor     %r11d, %r11d            /* pass counter: 0 = A->B, 1 = B->A */

.Lhalf:
    /* r12 = source array, r13 = destination array */
    lea     -2(%rbx), %r8           /* interior element count n-2 */
    test    %r8, %r8
    jle     .Lhdone                 /* no interior elements at all */

    mov     %r8, %rsi
    shr     $2, %rsi                /* k = (n-2) >> 2  full 4-double vectors */
    and     $3, %r8                 /* m = (n-2) & 3   scalar tail elements  */

    /* --- vector loop: vectors start at i = 1, 5, 9, ...; rax = 8*(i-1) --- */
    xor     %eax, %eax              /* rax = byte cursor, starts at 0 */
    test    %rsi, %rsi
    jz      .Ltail
    .p2align 4
.Lvloop:
    vmovupd (%r12,%rax), %ymm0      /* elements i-1 .. i+2 */
    vmovupd 8(%r12,%rax), %ymm1     /* elements i   .. i+3 */
    vmovupd 16(%r12,%rax), %ymm2    /* elements i+1 .. i+4 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, 8(%r13,%rax)     /* store elements i .. i+3 */
    add     $32, %rax
    dec     %rsi
    jnz     .Lvloop

    /* --- scalar tail: last m interior elements, rax continues from 32k --- */
.Ltail:
    mov     %r8, %rcx
    test    %rcx, %rcx
    jz      .Lhdone
.Lsloop:
    vmovsd  (%r12,%rax), %xmm0      /* element i-1 */
    vmovsd  8(%r12,%rax), %xmm1     /* element i   */
    vmovsd  16(%r12,%rax), %xmm2    /* element i+1 */
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%r13,%rax)     /* store element i */
    add     $8, %rax
    dec     %rcx
    jnz     .Lsloop

.Lhdone:
    /* Swap source/destination for the second half-step (and back after
       the second pass, so the pair of xchg cancels over each timestep). */
    xchg    %r12, %r13
    inc     %r11
    cmp     $2, %r11
    jb      .Lhalf                  /* run the half-step body twice */

.Lnext:
    dec     %rdi
    jnz     .Ltimestep

    /* Epilogue */
    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
