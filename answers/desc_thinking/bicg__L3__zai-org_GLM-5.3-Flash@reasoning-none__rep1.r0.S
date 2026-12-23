/* =============================================================================
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 *   s = A^T * r   (m doubles):   s[j] = sum_i r[i] * A[i*m + j]
 *   q = A   * p   (n doubles):   q[i] = sum_j A[i*m + j] * p[j]
 *
 * A is n x m, row-major: A[i*m + j].
 *
 * Reference order (fused kernel):
 *   for i = 0 .. n-1:
 *     q[i] = 0
 *     for j = 0 .. m-1:
 *       s[j] += r[i] * A[i*m+j]
 *       q[i] += A[i*m+j] * p[j]
 *
 * Implementation notes:
 *   - s is zeroed first, then updated one row at a time with 4-wide AVX
 *     ops (+ scalar remaainder loop).  Each s[j] therefore receives its
 *     contributions in exactly the same ascending-i order as the reference,
 *     so the s updates keep the reference summation order element-wise.
 *   - q is computed per row as a 4-wide partial-sum dot product that is
 *     horizontally reduced at the end of each row.
 *   - Only plain AVX mul/add is used (no FMA), so every multiply/add has
 *     exactly the rounding of the scalar C code.
 *
 * Registers (System V AMD64):
 *   rdi = m    (kept)              rsi = n    (row countdown, cleared to 0)
 *   rdx = m-3  (vector bound)      rcx = s    r8  = q cursor    r9 = p
 *   r10 = r cursor                 r11 = A row cursor             rax = j
 * Only caller-saved registers are clobbered, so no callee-save push/pop
 * and no stack frame are required.  No function calls, no AVX-512.
 * ========================================================================== */

    .text
    .p2align 4
    .globl  bicg
    .type   bicg, @function

bicg:
    /* 7th argument (r) is the first stack argument */
    movq    8(%rsp), %r10           /* r10 = r                       */
    movq    %rdx, %r11              /* r11 = A (row 0 base)          */
    leaq    -3(%rdi), %rdx          /* rdx = m - 3 (last full chunk) */

    /* ---------------- s[0 .. m-1] = 0 ---------------- */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
.Lzvec:                             /* 4 doubles at a time           */
    cmpq    %rdx, %rax
    jge     .Lztail
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lzvec
.Lztail:                            /* remaining 0..3 doubles        */
    cmpq    %rdi, %rax
    jge     .Lpre
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lztail

.Lpre:
    testq   %rsi, %rsi              /* defensive: nothing to do if n==0 */
    jz      .Ldone

    /* ---------------- one A row per iteration ---------------- */
.Lrowstart:
    vbroadcastsd (%r10), %ymm2      /* ymm2 = r[i] (all lanes)       */
    addq    $8, %r10

    vxorpd  %ymm4, %ymm4, %ymm4     /* q vector accumulator          */
    vxorpd  %xmm3, %xmm3, %xmm3     /* q scalar-tail accumulator     */
    xorl    %eax, %eax

.Lvloop:
    cmpq    %rdx, %rax
    jge     .Lvtail
    vmovupd (%r11,%rax,8), %ymm0           /* a = A[i][j..j+3]        */
    vmulpd  %ymm2, %ymm0, %ymm1            /* r[i] * a                */
    vaddpd  (%rcx,%rax,8), %ymm1, %ymm1    /* s[j..j+3] + r[i]*a      */
    vmovupd %ymm1, (%rcx,%rax,8)           /* s[j..j+3] updated       */
    vmulpd  (%r9,%rax,8), %ymm0, %ymm0     /* a * p[j..j+3]           */
    vaddpd  %ymm0, %ymm4, %ymm4            /* accumulate q            */
    addq    $4, %rax
    jmp     .Lvloop

.Lvtail:                            /* scalar remainder, 0..3 items  */
    cmpq    %rdi, %rax
    jge     .Lhsum
    vmovsd  (%r11,%rax,8), %xmm0           /* a = A[i][j]             */
    vmulsd  %xmm2, %xmm0, %xmm0            /* r[i] * a  (xmm2 lane0)  */
    vmovsd  (%rcx,%rax,8), %xmm5           /* s[j]                    */
    vaddsd  %xmm0, %xmm5, %xmm5            /* s[j] + r[i]*a           */
    vmovsd  %xmm5, (%rcx,%rax,8)
    vmovsd  (%r11,%rax,8), %xmm0           /* reload a                */
    vmulsd  (%r9,%rax,8), %xmm0, %xmm0     /* a * p[j]                */
    vaddsd  %xmm0, %xmm3, %xmm3
    incq    %rax
    jmp     .Lvtail

.Lhsum:                             /* q[i] = vector total + tail    */
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm4            /* pair the four lanes     */
    vhaddpd %xmm4, %xmm4, %xmm0            /* total in every lane     */
    vaddsd  %xmm3, %xmm0, %xmm0            /* add scalar tail part    */
    vmovsd  %xmm0, (%r8)                   /* q[i] = ...              */
    addq    $8, %r8

    leaq    (%r11,%rdi,8), %r11            /* next A row (i*m doubles)*/
    decq    %rsi
    jne     .Lrowstart

.Ldone:
    vzeroupper
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
