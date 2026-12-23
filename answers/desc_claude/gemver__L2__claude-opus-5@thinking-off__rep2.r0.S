    .text
    .globl gemver
    .type gemver, @function

/* void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * rdi = n
 * xmm0 = alpha
 * xmm1 = beta
 * rsi = A
 * rdx = u1
 * rcx = v1
 * r8  = u2
 * r9  = v2
 * 8(%rsp)  = w
 * 16(%rsp) = x
 * 24(%rsp) = y
 * 32(%rsp) = z
 */

gemver:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* load stack arguments (relative to rbp: return addr at 8(%rbp)) */
    mov     16(%rbp), %r10          /* w */
    mov     24(%rbp), %r11          /* x */
    mov     32(%rbp), %r14          /* y */
    mov     40(%rbp), %r15          /* z */

    mov     %rdi, %rbx              /* n */
    test    %rbx, %rbx
    jle     .Ldone

    /* save pointers in memory-stable registers */
    /* rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2 */
    /* r10 = w, r11 = x, r14 = y, r15 = z */

    /* alpha in xmm0, beta in xmm1 -> broadcast later; keep safe copies */
    vmovsd  %xmm0, %xmm0, %xmm14    /* alpha */
    vmovsd  %xmm1, %xmm1, %xmm15    /* beta  */

/* ============================================================
 * Step 1: A = A + u1*v1^T + u2*v2^T
 * ============================================================ */
    xor     %r12, %r12              /* i = 0 */
    mov     %rsi, %rax              /* row pointer = A */
.Lstep1_row:
    vbroadcastsd (%rdx,%r12,8), %ymm0   /* u1[i] */
    vbroadcastsd (%r8,%r12,8), %ymm1    /* u2[i] */

    xor     %rdi, %rdi              /* j = 0 */
    mov     %rbx, %r13
    and     $-4, %r13               /* n rounded down to multiple of 4 */
    test    %r13, %r13
    jle     .Lstep1_tail
.Lstep1_v4:
    vmovupd (%rcx,%rdi,8), %ymm2    /* v1[j..j+3] */
    vmovupd (%r9,%rdi,8), %ymm3     /* v2[j..j+3] */
    vmovupd (%rax,%rdi,8), %ymm4    /* A[i][j..j+3] */
    vfmadd231pd %ymm0, %ymm2, %ymm4
    vfmadd231pd %ymm1, %ymm3, %ymm4
    vmovupd %ymm4, (%rax,%rdi,8)
    add     $4, %rdi
    cmp     %r13, %rdi
    jl      .Lstep1_v4
.Lstep1_tail:
    cmp     %rbx, %rdi
    jge     .Lstep1_row_done
.Lstep1_s1:
    vmovsd  (%rcx,%rdi,8), %xmm2
    vmovsd  (%r9,%rdi,8), %xmm3
    vmovsd  (%rax,%rdi,8), %xmm4
    vfmadd231sd %xmm0, %xmm2, %xmm4
    vfmadd231sd %xmm1, %xmm3, %xmm4
    vmovsd  %xmm4, (%rax,%rdi,8)
    add     $1, %rdi
    cmp     %rbx, %rdi
    jl      .Lstep1_s1
.Lstep1_row_done:
    lea     (%rax,%rbx,8), %rax     /* row += n */
    add     $1, %r12
    cmp     %rbx, %r12
    jl      .Lstep1_row

/* ============================================================
 * Step 2: x = x + beta * A^T * y + z
 *
 * Done as: x[j] += z[j]  (first), then for each row i:
 *          x[j] += beta*y[i]*A[i][j]
 * ============================================================ */
    xor     %rdi, %rdi
    mov     %rbx, %r13
    and     $-4, %r13
    test    %r13, %r13
    jle     .Lstep2a_tail
.Lstep2a_v4:
    vmovupd (%r11,%rdi,8), %ymm0
    vmovupd (%r15,%rdi,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rdi,8)
    add     $4, %rdi
    cmp     %r13, %rdi
    jl      .Lstep2a_v4
.Lstep2a_tail:
    cmp     %rbx, %rdi
    jge     .Lstep2a_done
.Lstep2a_s1:
    vmovsd  (%r11,%rdi,8), %xmm0
    vmovsd  (%r15,%rdi,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rdi,8)
    add     $1, %rdi
    cmp     %rbx, %rdi
    jl      .Lstep2a_s1
.Lstep2a_done:

    /* now accumulate beta * A^T * y  into x */
    xor     %r12, %r12              /* i = 0 */
    mov     %rsi, %rax              /* row pointer */
.Lstep2_row:
    vmovsd  (%r14,%r12,8), %xmm0    /* y[i] */
    vmulsd  %xmm15, %xmm0, %xmm0    /* beta*y[i] */
    vbroadcastsd %xmm0, %ymm0

    xor     %rdi, %rdi
    mov     %rbx, %r13
    and     $-4, %r13
    test    %r13, %r13
    jle     .Lstep2_tail
.Lstep2_v4:
    vmovupd (%rax,%rdi,8), %ymm1
    vmovupd (%r11,%rdi,8), %ymm2
    vfmadd231pd %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%r11,%rdi,8)
    add     $4, %rdi
    cmp     %r13, %rdi
    jl      .Lstep2_v4
.Lstep2_tail:
    cmp     %rbx, %rdi
    jge     .Lstep2_row_done
.Lstep2_s1:
    vmovsd  (%rax,%rdi,8), %xmm1
    vmovsd  (%r11,%rdi,8), %xmm2
    vfmadd231sd %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, (%r11,%rdi,8)
    add     $1, %rdi
    cmp     %rbx, %rdi
    jl      .Lstep2_s1
.Lstep2_row_done:
    lea     (%rax,%rbx,8), %rax
    add     $1, %r12
    cmp     %rbx, %r12
    jl      .Lstep2_row

/* ============================================================
 * Step 3: w = w + alpha * A * x
 * ============================================================ */
    xor     %r12, %r12              /* i = 0 */
    mov     %rsi, %rax              /* row pointer */
.Lstep3_row:
    vxorpd  %ymm0, %ymm0, %ymm0     /* acc vector */
    vxorpd  %xmm5, %xmm5, %xmm5     /* scalar acc */

    xor     %rdi, %rdi
    mov     %rbx, %r13
    and     $-4, %r13
    test    %r13, %r13
    jle     .Lstep3_tail
.Lstep3_v4:
    vmovupd (%rax,%rdi,8), %ymm1
    vmovupd (%r11,%rdi,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    add     $4, %rdi
    cmp     %r13, %rdi
    jl      .Lstep3_v4
.Lstep3_tail:
    cmp     %rbx, %rdi
    jge     .Lstep3_reduce
.Lstep3_s1:
    vmovsd  (%rax,%rdi,8), %xmm1
    vmovsd  (%r11,%rdi,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm5
    add     $1, %rdi
    cmp     %rbx, %rdi
    jl      .Lstep3_s1
.Lstep3_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm5, %xmm0, %xmm0     /* total dot product */

    vmovsd  (%r10,%r12,8), %xmm2    /* w[i] */
    vfmadd231sd %xmm14, %xmm0, %xmm2
    vmovsd  %xmm2, (%r10,%r12,8)

    lea     (%rax,%rbx,8), %rax
    add     $1, %r12
    cmp     %rbx, %r12
    jl      .Lstep3_row

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
