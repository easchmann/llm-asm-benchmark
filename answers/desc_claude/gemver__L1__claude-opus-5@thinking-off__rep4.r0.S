    .text
    .globl gemver
    .type gemver, @function

/*
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * Registers on entry:
 *   rdi = n
 *   xmm0 = alpha, xmm1 = beta
 *   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
 *   8(rsp)  = w
 *   16(rsp) = x
 *   24(rsp) = y
 *   32(rsp) = z
 */

gemver:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* load stack args (after 6 pushes + saved rbp: w is at 16(%rbp)) */
    mov     16(%rbp), %r10          /* w */
    mov     24(%rbp), %r11          /* x */
    mov     32(%rbp), %r12          /* y */
    mov     40(%rbp), %r13          /* z */

    test    %rdi, %rdi
    jle     .Ldone

    /* keep things in stable registers:
       rbx = n
       rsi = A
       rdx = u1, rcx = v1, r8 = u2, r9 = v2
       r10 = w, r11 = x, r12 = y, r13 = z
       xmm0 = alpha, xmm1 = beta
    */
    mov     %rdi, %rbx

    /* ---------------- Phase 1: A += u1*v1^T + u2*v2^T ---------------- */

    xor     %r14, %r14              /* i = 0 */
    mov     %rsi, %r15              /* row pointer = A */
.Lp1_row:
    vbroadcastsd (%rdx,%r14,8), %ymm2   /* u1[i] */
    vbroadcastsd (%r8,%r14,8), %ymm3    /* u2[i] */

    xor     %rax, %rax              /* j = 0 */

    mov     %rbx, %rdi
    and     $-4, %rdi               /* n rounded down to multiple of 4 */
    cmp     $0, %rdi
    je      .Lp1_tail

.Lp1_vec:
    vmovupd (%rcx,%rax,8), %ymm4    /* v1[j..] */
    vmovupd (%r9,%rax,8), %ymm5     /* v2[j..] */
    vmovupd (%r15,%rax,8), %ymm6    /* A[i][j..] */
    vfmadd231pd %ymm2, %ymm4, %ymm6
    vfmadd231pd %ymm3, %ymm5, %ymm6
    vmovupd %ymm6, (%r15,%rax,8)
    add     $4, %rax
    cmp     %rdi, %rax
    jb      .Lp1_vec

.Lp1_tail:
    cmp     %rbx, %rax
    jae     .Lp1_row_done
.Lp1_tail_loop:
    vmovsd  (%rcx,%rax,8), %xmm4
    vmovsd  (%r9,%rax,8), %xmm5
    vmovsd  (%r15,%rax,8), %xmm6
    vfmadd231sd %xmm2, %xmm4, %xmm6
    vfmadd231sd %xmm3, %xmm5, %xmm6
    vmovsd  %xmm6, (%r15,%rax,8)
    add     $1, %rax
    cmp     %rbx, %rax
    jb      .Lp1_tail_loop

.Lp1_row_done:
    lea     (%r15,%rbx,8), %r15     /* next row */
    add     $1, %r14
    cmp     %rbx, %r14
    jb      .Lp1_row

    /* ---------------- Phase 2: x += beta * A^T * y ---------------- */
    /* Column-oriented via row accumulation:
       for each row j:  x[0..n-1] += (beta*y[j]) * A[j][0..n-1]
    */
    vbroadcastsd %xmm1, %ymm1       /* beta broadcast (keep xmm1 low = beta) */

    xor     %r14, %r14              /* j = 0 */
    mov     %rsi, %r15              /* row pointer */
.Lp2_row:
    vbroadcastsd (%r12,%r14,8), %ymm2   /* y[j] */
    vmulpd  %ymm1, %ymm2, %ymm2         /* beta*y[j] */

    xor     %rax, %rax
    mov     %rbx, %rdi
    and     $-4, %rdi
    cmp     $0, %rdi
    je      .Lp2_tail

.Lp2_vec:
    vmovupd (%r15,%rax,8), %ymm4    /* A[j][k..] */
    vmovupd (%r11,%rax,8), %ymm6    /* x[k..] */
    vfmadd231pd %ymm2, %ymm4, %ymm6
    vmovupd %ymm6, (%r11,%rax,8)
    add     $4, %rax
    cmp     %rdi, %rax
    jb      .Lp2_vec

.Lp2_tail:
    cmp     %rbx, %rax
    jae     .Lp2_row_done
.Lp2_tail_loop:
    vmovsd  (%r15,%rax,8), %xmm4
    vmovsd  (%r11,%rax,8), %xmm6
    vfmadd231sd %xmm2, %xmm4, %xmm6
    vmovsd  %xmm6, (%r11,%rax,8)
    add     $1, %rax
    cmp     %rbx, %rax
    jb      .Lp2_tail_loop

.Lp2_row_done:
    lea     (%r15,%rbx,8), %r15
    add     $1, %r14
    cmp     %rbx, %r14
    jb      .Lp2_row

    /* ---------------- Phase 3: x += z ---------------- */
    xor     %rax, %rax
    mov     %rbx, %rdi
    and     $-4, %rdi
    cmp     $0, %rdi
    je      .Lp3_tail
.Lp3_vec:
    vmovupd (%r11,%rax,8), %ymm4
    vaddpd  (%r13,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    add     $4, %rax
    cmp     %rdi, %rax
    jb      .Lp3_vec
.Lp3_tail:
    cmp     %rbx, %rax
    jae     .Lp3_done
.Lp3_tail_loop:
    vmovsd  (%r11,%rax,8), %xmm4
    vaddsd  (%r13,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)
    add     $1, %rax
    cmp     %rbx, %rax
    jb      .Lp3_tail_loop
.Lp3_done:

    /* ---------------- Phase 4: w += alpha * A * x ---------------- */
    /* xmm0 still holds alpha (scalar).  Nothing above clobbered xmm0. */

    xor     %r14, %r14              /* i = 0 */
    mov     %rsi, %r15              /* row pointer */
.Lp4_row:
    vxorpd  %ymm2, %ymm2, %ymm2     /* acc0 */
    vxorpd  %ymm3, %ymm3, %ymm3     /* acc1 */

    xor     %rax, %rax
    mov     %rbx, %rdi
    and     $-8, %rdi
    cmp     $0, %rdi
    je      .Lp4_vec4

.Lp4_vec8:
    vmovupd (%r15,%rax,8), %ymm4
    vmovupd 32(%r15,%rax,8), %ymm5
    vmovupd (%r11,%rax,8), %ymm6
    vmovupd 32(%r11,%rax,8), %ymm7
    vfmadd231pd %ymm4, %ymm6, %ymm2
    vfmadd231pd %ymm5, %ymm7, %ymm3
    add     $8, %rax
    cmp     %rdi, %rax
    jb      .Lp4_vec8

.Lp4_vec4:
    vaddpd  %ymm3, %ymm2, %ymm2
    mov     %rbx, %rdi
    and     $-4, %rdi
    cmp     %rdi, %rax
    jae     .Lp4_hsum
.Lp4_vec4_loop:
    vmovupd (%r15,%rax,8), %ymm4
    vmovupd (%r11,%rax,8), %ymm6
    vfmadd231pd %ymm4, %ymm6, %ymm2
    add     $4, %rax
    cmp     %rdi, %rax
    jb      .Lp4_vec4_loop

.Lp4_hsum:
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2     /* xmm2 = scalar dot so far */

    cmp     %rbx, %rax
    jae     .Lp4_store
.Lp4_tail_loop:
    vmovsd  (%r15,%rax,8), %xmm4
    vmovsd  (%r11,%rax,8), %xmm6
    vfmadd231sd %xmm4, %xmm6, %xmm2
    add     $1, %rax
    cmp     %rbx, %rax
    jb      .Lp4_tail_loop

.Lp4_store:
    vmovsd  (%r10,%r14,8), %xmm6
    vfmadd231sd %xmm0, %xmm2, %xmm6 /* w[i] += alpha * dot */
    vmovsd  %xmm6, (%r10,%r14,8)

    lea     (%r15,%rbx,8), %r15
    add     $1, %r14
    cmp     %rbx, %r14
    jb      .Lp4_row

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
