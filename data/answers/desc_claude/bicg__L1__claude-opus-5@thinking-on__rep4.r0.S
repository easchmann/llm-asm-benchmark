/* bicg: BiCG kernel (PolyBench-style)
 *
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * SysV argument mapping:
 *   rdi = m
 *   rsi = n
 *   rdx = A        (n x m, row-major)
 *   rcx = s        (m elements, output)
 *   r8  = q        (n elements, output)
 *   r9  = p        (m elements)
 *   [rsp+8] = r    (n elements)   -> [rbp+16] after prologue
 *
 * Requires AVX (no FMA, no AVX-512).
 */

    .text
    .globl  bicg
    .type   bicg, @function
    .p2align 4
bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12

    movq    16(%rbp), %r10          /* r pointer (7th argument) */

/* ---------------------------------------------------------------- */
/* s[0..m-1] = 0                                                    */
/* ---------------------------------------------------------------- */
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rdi, %rax              /* remaining count */
    movq    %rcx, %r11              /* running s pointer */

    .p2align 4
.Lzero4:
    cmpq    $4, %rax
    jl      .Lzero1
    vmovupd %ymm0, (%r11)
    addq    $32, %r11
    subq    $4, %rax
    jmp     .Lzero4

.Lzero1:
    testq   %rax, %rax
    jz      .Lzero_done
    .p2align 4
.Lzero1_loop:
    vmovsd  %xmm0, (%r11)
    addq    $8, %r11
    decq    %rax
    jnz     .Lzero1_loop
.Lzero_done:

/* ---------------------------------------------------------------- */
/* main row loop                                                    */
/* ---------------------------------------------------------------- */
    xorq    %r12, %r12              /* i = 0 */

    .p2align 4
.Lrow:
    cmpq    %rsi, %r12
    jge     .Ldone

    vbroadcastsd (%r10,%r12,8), %ymm3   /* r[i] broadcast */
    vxorpd  %ymm0, %ymm0, %ymm0         /* vector acc 0 */
    vxorpd  %ymm1, %ymm1, %ymm1         /* vector acc 1 */
    vxorpd  %xmm8, %xmm8, %xmm8         /* scalar acc   */

    xorq    %r11, %r11                  /* j = 0 */
    movq    %rdi, %rax                  /* remaining columns */

    .p2align 4
.Lj8:
    cmpq    $8, %rax
    jl      .Lj4

    vmovupd (%rdx,%r11,8), %ymm4
    vmovupd 32(%rdx,%r11,8), %ymm5

    /* q[i] partial: acc += A[i][j] * p[j] */
    vmulpd  (%r9,%r11,8), %ymm4, %ymm6
    vmulpd  32(%r9,%r11,8), %ymm5, %ymm7
    vaddpd  %ymm6, %ymm0, %ymm0
    vaddpd  %ymm7, %ymm1, %ymm1

    /* s[j] += r[i] * A[i][j] */
    vmulpd  %ymm3, %ymm4, %ymm6
    vmulpd  %ymm3, %ymm5, %ymm7
    vaddpd  (%rcx,%r11,8), %ymm6, %ymm6
    vaddpd  32(%rcx,%r11,8), %ymm7, %ymm7
    vmovupd %ymm6, (%rcx,%r11,8)
    vmovupd %ymm7, 32(%rcx,%r11,8)

    addq    $8, %r11
    subq    $8, %rax
    jmp     .Lj8

    .p2align 4
.Lj4:
    cmpq    $4, %rax
    jl      .Lj1

    vmovupd (%rdx,%r11,8), %ymm4
    vmulpd  (%r9,%r11,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm4, %ymm6
    vaddpd  (%rcx,%r11,8), %ymm6, %ymm6
    vmovupd %ymm6, (%rcx,%r11,8)

    addq    $4, %r11
    subq    $4, %rax

.Lj1:
    testq   %rax, %rax
    jz      .Lreduce

    .p2align 4
.Lj1_loop:
    vmovsd  (%rdx,%r11,8), %xmm4
    vmulsd  (%r9,%r11,8), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm8, %xmm8
    vmulsd  %xmm3, %xmm4, %xmm6
    vaddsd  (%rcx,%r11,8), %xmm6, %xmm6
    vmovsd  %xmm6, (%rcx,%r11,8)
    addq    $8, %r11
    decq    %rax
    jnz     .Lj1_loop

.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%r12,8)

    leaq    (%rdx,%rdi,8), %rdx     /* advance to next row of A */
    incq    %r12
    jmp     .Lrow

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
