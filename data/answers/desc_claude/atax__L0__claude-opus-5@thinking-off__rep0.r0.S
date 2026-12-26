/* atax: y = A^T * (A * x)
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Requires AVX (uses AVX/AVX2 256-bit loads, FMA is NOT assumed).
 */

    .text
    .globl  atax
    .type   atax, @function

atax:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Guard: m >= 1, n >= 1 per contract, but be safe. */
    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    mov     %rdi, %r12          /* r12 = m                      */
    mov     %rsi, %r13          /* r13 = n                      */
    mov     %rdx, %r14          /* r14 = A row pointer          */
    mov     %rcx, %r15          /* r15 = x                      */
    mov     %r8,  %rbx          /* rbx = y                      */
    /* r9 = tmp (kept in r9)                                    */

    lea     0(,%r13,8), %r10    /* r10 = n*8 = row stride bytes */

/* ---------------------------------------------------------------
 * Phase 0: zero y[0..n-1]
 * --------------------------------------------------------------- */
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %rax, %rax          /* index j */

    mov     %r13, %rcx
    and     $-4, %rcx           /* rcx = n & ~3 */
    jmp     .Lz4_test
.Lz4_body:
    vmovupd %ymm0, (%rbx,%rax,8)
    add     $4, %rax
.Lz4_test:
    cmp     %rcx, %rax
    jb      .Lz4_body

.Lz1_test:
    cmp     %r13, %rax
    jae     .Lzdone
    vmovsd  %xmm0, (%rbx,%rax,8)
    inc     %rax
    jmp     .Lz1_test
.Lzdone:

/* ---------------------------------------------------------------
 * Main loop over rows i = 0 .. m-1
 * --------------------------------------------------------------- */
    xor     %r11, %r11          /* r11 = i */

.Lrow_loop:

    /* ---------------------------------------------------------
     * Pass 1: s = sum_j A[i][j] * x[j]
     * 4 accumulators of 4 doubles each -> 16 doubles / iteration
     * --------------------------------------------------------- */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xor     %rax, %rax          /* j */

    mov     %r13, %rcx
    and     $-16, %rcx          /* n & ~15 */
    jz      .Ld4_pre

.Ld16_body:
    vmovupd 0(%r14,%rax,8),   %ymm4
    vmovupd 32(%r14,%rax,8),  %ymm5
    vmovupd 64(%r14,%rax,8),  %ymm6
    vmovupd 96(%r14,%rax,8),  %ymm7

    vmulpd  0(%r15,%rax,8),   %ymm4, %ymm4
    vmulpd  32(%r15,%rax,8),  %ymm5, %ymm5
    vmulpd  64(%r15,%rax,8),  %ymm6, %ymm6
    vmulpd  96(%r15,%rax,8),  %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    add     $16, %rax
    cmp     %rcx, %rax
    jb      .Ld16_body

.Ld4_pre:
    /* fold ymm1..3 into ymm0 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    mov     %r13, %rcx
    and     $-4, %rcx           /* n & ~3 */
    cmp     %rcx, %rax
    jae     .Ld_horiz

.Ld4_body:
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  (%r15,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $4, %rax
    cmp     %rcx, %rax
    jb      .Ld4_body

.Ld_horiz:
    /* horizontal sum of ymm0 -> xmm0 (scalar) */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* scalar tail */
.Ld1_test:
    cmp     %r13, %rax
    jae     .Ld_store
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  (%r15,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    inc     %rax
    jmp     .Ld1_test

.Ld_store:
    vmovsd  %xmm0, (%r9,%r11,8)     /* tmp[i] = s */

    /* broadcast s into ymm8 */
    vbroadcastsd %xmm0, %ymm8

    /* ---------------------------------------------------------
     * Pass 2: y[j] += A[i][j] * s
     * 16 doubles / iteration
     * --------------------------------------------------------- */
    xor     %rax, %rax

    mov     %r13, %rcx
    and     $-16, %rcx
    jz      .Lu4_pre

.Lu16_body:
    vmovupd 0(%r14,%rax,8),  %ymm0
    vmovupd 32(%r14,%rax,8), %ymm1
    vmovupd 64(%r14,%rax,8), %ymm2
    vmovupd 96(%r14,%rax,8), %ymm3

    vmulpd  %ymm8, %ymm0, %ymm0
    vmulpd  %ymm8, %ymm1, %ymm1
    vmulpd  %ymm8, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm3, %ymm3

    vaddpd  0(%rbx,%rax,8),  %ymm0, %ymm0
    vaddpd  32(%rbx,%rax,8), %ymm1, %ymm1
    vaddpd  64(%rbx,%rax,8), %ymm2, %ymm2
    vaddpd  96(%rbx,%rax,8), %ymm3, %ymm3

    vmovupd %ymm0, 0(%rbx,%rax,8)
    vmovupd %ymm1, 32(%rbx,%rax,8)
    vmovupd %ymm2, 64(%rbx,%rax,8)
    vmovupd %ymm3, 96(%rbx,%rax,8)

    add     $16, %rax
    cmp     %rcx, %rax
    jb      .Lu16_body

.Lu4_pre:
    mov     %r13, %rcx
    and     $-4, %rcx
    cmp     %rcx, %rax
    jae     .Lu1_test

.Lu4_body:
    vmovupd (%r14,%rax,8), %ymm0
    vmulpd  %ymm8, %ymm0, %ymm0
    vaddpd  (%rbx,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%rax,8)
    add     $4, %rax
    cmp     %rcx, %rax
    jb      .Lu4_body

.Lu1_test:
    cmp     %r13, %rax
    jae     .Lrow_next
    vmovsd  (%r14,%rax,8), %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0
    vaddsd  (%rbx,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%rax,8)
    inc     %rax
    jmp     .Lu1_test

.Lrow_next:
    add     %r10, %r14          /* advance A to next row */
    inc     %r11
    cmp     %r12, %r11
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
