/* mvt: x1[i] += sum_j A[i][j]*y_1[j] ;  x2[i] += sum_j A[j][i]*y_2[j]
 *
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Both results are produced in a single pass over the rows of A:
 *   for i in 0..n-1:
 *       x1[i] += dot(A[i][:], y_1)          (reduction over the row)
 *       x2[:] += y_2[i] * A[i][:]           (axpy over the row)
 *
 * call-id: 079367
 */

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    push    %rbx
    push    %r12

    test    %rdi, %rdi
    jle     .Lend                   /* n <= 0 : nothing to do */

    mov     %rdi, %rbx
    and     $-8, %rbx               /* limit for 8-wide blocks */
    mov     %rdi, %r12
    and     $-4, %r12               /* limit for 4-wide blocks */

    mov     %rdi, %r11
    shl     $3, %r11                /* row stride in bytes = n*8 */

    xor     %r10, %r10              /* i = 0 */

/* ---------------- loop over rows ---------------- */
.Lrow:
    vxorpd  %xmm0, %xmm0, %xmm0     /* accumulator 0 (zeroes full ymm0) */
    vxorpd  %xmm5, %xmm5, %xmm5     /* accumulator 1 */
    vbroadcastsd (%r8,%r10,8), %ymm1    /* ymm1 = y_2[i] in all lanes */

    xor     %rax, %rax              /* j = 0 */

    cmp     %rbx, %rax
    jge     .Lblk4

/* ---- 8 doubles per iteration ---- */
.Lblk8:
    vmovupd (%r9,%rax,8), %ymm2
    vmovupd 32(%r9,%rax,8), %ymm6

    vmulpd  (%rcx,%rax,8), %ymm2, %ymm3
    vmulpd  32(%rcx,%rax,8), %ymm6, %ymm7
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm7, %ymm5, %ymm5

    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm6, %ymm6
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  32(%rdx,%rax,8), %ymm6, %ymm6
    vmovupd %ymm2, (%rdx,%rax,8)
    vmovupd %ymm6, 32(%rdx,%rax,8)

    add     $8, %rax
    cmp     %rbx, %rax
    jl      .Lblk8

/* ---- at most one 4-wide block left ---- */
.Lblk4:
    cmp     %r12, %rax
    jge     .Lhsum

    vmovupd (%r9,%rax,8), %ymm2
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)

    add     $4, %rax

/* ---- horizontal reduction of the row dot product ---- */
.Lhsum:
    vaddpd  %ymm5, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm3
    vaddpd  %xmm3, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

/* ---- scalar remainder (n % 4 elements) ---- */
    cmp     %rdi, %rax
    jge     .Lstore
.Ltail:
    vmovsd  (%r9,%rax,8), %xmm2         /* A[i][j] */
    vmovsd  (%rcx,%rax,8), %xmm3        /* y_1[j]  */
    vmulsd  %xmm3, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    vmulsd  %xmm1, %xmm2, %xmm4         /* A[i][j] * y_2[i] */
    vaddsd  (%rdx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%rax,8)

    add     $1, %rax
    cmp     %rdi, %rax
    jl      .Ltail

.Lstore:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)

    add     %r11, %r9                   /* next row of A */
    add     $1, %r10
    cmp     %rdi, %r10
    jl      .Lrow

.Lend:
    vzeroupper
    pop     %r12
    pop     %rbx
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
