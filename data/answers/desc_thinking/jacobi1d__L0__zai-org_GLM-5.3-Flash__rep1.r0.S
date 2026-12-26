/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64 ABI: tsteps -> rdi, n -> rsi, A -> rdx, B -> rcx
 *
 * for (t = 0; t < tsteps; t++) {
 *     for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *     for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 * }
 *
 * Uses AVX (ymm) for the vectorizable part and a scalar tail for
 * the remaining (n-2) % 4 elements. Division by the constant 3.0
 * (not multiplication by 1/3) so results are bit-identical to the
 * reference code. Elements 0 and n-1 are never written.
 */

    .section .rodata
    .align 32
three_c:
    .double 3.0
    .double 3.0
    .double 3.0
    .double 3.0

    .text
    .globl jacobi1d
    .type  jacobi1d, @function

/*
 * PASS src, dst :
 *   dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0   for i = 1 .. n-2
 *
 * Pointer setup:
 *   r8  -> src[i-1]   (starts at src + 0)
 *   r9  -> dst[i]     (starts at dst + 8)   [i = 1]
 *   r10 -> src[i]     (starts at src + 8)
 *   r11 -> src[i+1]   (starts at src + 16)
 *   rax is the loop counter; src/dst/рsi (n) are preserved.
 *   Vector loop handles 4 doubles per iteration; remainder < 4 is
 *   handled element-wise (so no out-of-bounds stores).
 */
    .macro PASS src, dst
    mov    \src, %r8
    lea    8(\dst), %r9
    lea    8(\src), %r10
    lea    16(\src), %r11

    mov    %rsi, %rax
    sub    $2, %rax              /* count = n - 2 */
    shr    $2, %rax              /* full vector iterations */
    test   %rax, %rax
    jz     .Ltail\@

    .p2align 4
.Lvec\@:
    vmovupd (%r10), %ymm0        /* src[i]   .. src[i+3]   */
    vmovupd (%r8),  %ymm1        /* src[i-1] .. src[i+2]   */
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r11), %ymm2        /* src[i+1] .. src[i+4]   */
    vaddpd  %ymm2, %ymm1, %ymm1
    vdivpd  three_c(%rip), %ymm1, %ymm1
    vmovupd %ymm1, (%r9)         /* dst[i] .. dst[i+3]     */
    add     $32, %r8
    add     $32, %r9
    add     $32, %r10
    add     $32, %r11
    dec     %rax
    jnz     .Lvec\@

.Ltail\@:
    mov    %rsi, %rax
    sub    $2, %rax
    and    $3, %rax              /* remaining elements */
    jz     .Lend\@

    .p2align 4
.Lsca\@:
    vmovsd (%r10), %xmm0
    vmovsd (%r8),  %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd (%r11), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vdivsd three_c(%rip), %xmm1, %xmm1
    vmovsd %xmm1, (%r9)
    add    $8, %r8
    add    $8, %r9
    add    $8, %r10
    add    $8, %r11
    dec    %rax
    jnz    .Lsca\@
.Lend\@:
    .endm

jacobi1d:
    push   %rbx                  /* callee-saved: holds tsteps */
    mov    %rdi, %rbx            /* tsteps                     */

.Ltime_loop:
    PASS   %rdx, %rcx            /* B[i] = (A[i-1]+A[i]+A[i+1])/3 */
    PASS   %rcx, %rdx            /* A[i] = (B[i-1]+B[i]+B[i+1])/3 */
    dec    %rbx
    jnz    .Ltime_loop

    vzeroupper
    pop    %rbx
    ret

    .size jacobi1d, . - jacobi1d
