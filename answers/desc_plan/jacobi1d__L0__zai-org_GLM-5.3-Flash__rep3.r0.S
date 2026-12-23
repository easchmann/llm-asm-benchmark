/* jacobi1d(tsteps in %rdi, n in %rsi, A in %rdx, B in %rcx)
 *
 * for (long t = 0; t < tsteps; t++) {
 *     for (long i = 1; i < n - 1; i++)
 *         B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *     for (long i = 1; i < n - 1; i++)
 *         A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 * }
 *
 * Only elements 1 .. n-2 of both arrays are written; A[0], A[n-1],
 * B[0] and B[n-1] are fixed boundary values.  Requires AVX (256-bit
 * integer/vector, no AVX-512).  All accesses are 8/32-byte, unaligned
 * loads/stores only.
 */

/* Register plan:
 *   %r12 = tsteps (countdown outer loop)     callee-saved
 *   %rbx = B pointer                         callee-saved
 *   %rdx = A pointer  (kept in argument reg)
 *   %rsi = n         (kept in argument reg)
 *   %r8  = inner index i (in elements)
 *   %r9  = scratch address
 *   %r10 = vector-loop bound (n-5)
 *   %r11 = tail-loop bound (n-2)
 *   %ymm0..%ymm3 = vector data / accumulator
 *   %ymm4 = broadcast 3.0 (never touched by legacy SSE, so it
 *           survives the scalar tail across timesteps)
 *   %xmm7 = scalar 3.0 for the tail (its ymm upper bits are clobbered
 *           by legacy SSE, but ymm7 is never used for vectors)
 */

    .section .rodata, "a"
    .align 8
three_const:
    .double 3.0

    .text
    .globl jacobi1d
    .p2align 4

/* SWEEP src, dst : dst[i] = (src[i-1]+src[i]+src[i+1])/3.0 for i=1..n-2 */
.macro SWEEP src, dst
    mov     $1, %r8                     /* i = 1                    */
    lea     -5(%rsi), %r10              /* vector bound: i <= n-5   */
.Lvec\@:
    cmp     %r10, %r8
    jg      .Ltail\@
    lea     -8(\src, %r8, 8), %r9       /* &src[i-1]                */
    vmovupd (%r9), %ymm0
    vmovupd 8(%r9), %ymm1
    vmovupd 16(%r9), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vdivpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (\dst, %r8, 8)
    add     $4, %r8
    cmp     %r10, %r8
    jle     .Lvec\@
.Ltail\@:
    lea     -2(%rsi), %r10              /* tail bound: i <= n-2     */
.Ltailloop\@:
    cmp     %r10, %r8
    jg      .Lendsweep\@
    lea     -8(\src, %r8, 8), %r9       /* &src[i-1]                */
    movsd   (%r9), %xmm0
    movsd   8(%r9), %xmm1
    movsd   16(%r9), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, (\dst, %r8, 8)
    inc     %r8
    cmp     %r10, %r8
    jle     .Ltailloop\@
.Lendsweep\@:
.endm

jacobi1d:
    push    %rbx
    push    %r12
    mov     %rdi, %r12                  /* tsteps                   */
    mov     %rcx, %rbx                  /* B                        */
    /* %rdx holds A, %rsi holds n */
    vbroadcastsd three_const(%rip), %ymm4
    movsd   three_const(%rip), %xmm7    /* scalar 3.0 for the tail  */

    test    %r12, %r12                  /* degrade gracefully if 0  */
    jz      .Ldone
.Ltime:
    SWEEP   %rdx, %rbx                  /* B[i] from A[i-1..i+1]    */
    SWEEP   %rbx, %rdx                  /* A[i] from B[i-1..i+1]    */
    dec     %r12
    jnz     .Ltime
.Ldone:
    pop     %r12
    pop     %rbx
    ret

    .size   jacobi1d, .-jacobi1d
    .section .note.GNU-stack, "", @progbits
