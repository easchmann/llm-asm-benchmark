    .text
    .globl gemver
    .type gemver, @function

/*
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * Register args:  rdi=n, xmm0=alpha, xmm1=beta, rsi=A,
 *                 rdx=u1, rcx=v1, r8=u2, r9=v2
 * Stack args:     16(%rbp)=w, 24(%rbp)=x, 32(%rbp)=y, 40(%rbp)=z
 *                 (after "push %rbp; mov %rsp,%rbp")
 */

/* local slots, relative to %rbp (pushed regs occupy -8 .. -40) */
    .set S_U1, -48
    .set S_V1, -56
    .set S_U2, -64
    .set S_V2, -72
    .set S_W,  -80
    .set S_X,  -88
    .set S_Y,  -96
    .set S_Z,  -104
    .set S_A,  -112
    .set S_N,  -120
    .set S_NB, -128          /* n*8 */

gemver:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $104, %rsp              /* room for slots -48 .. -128 */

    test    %rdi, %rdi
    jle     .Lepilogue

    /* save everything into slots */
    mov     %rdx, S_U1(%rbp)
    mov     %rcx, S_V1(%rbp)
    mov     %r8,  S_U2(%rbp)
    mov     %r9,  S_V2(%rbp)
    mov     %rsi, S_A(%rbp)
    mov     %rdi, S_N(%rbp)
    lea     0(,%rdi,8), %rax
    mov     %rax, S_NB(%rbp)

    mov     16(%rbp), %rax
    mov     %rax, S_W(%rbp)
    mov     24(%rbp), %rax
    mov     %rax, S_X(%rbp)
    mov     32(%rbp), %rax
    mov     %rax, S_Y(%rbp)
    mov     40(%rbp), %rax
    mov     %rax, S_Z(%rbp)

    vbroadcastsd %xmm0, %ymm14      /* alpha (preserved across phases) */
    vbroadcastsd %xmm1, %ymm15      /* beta  (preserved across phases) */

/* ====================================================================
 * Phase 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 *
 *   r12 = row pointer into A
 *   rbx = i
 *   r13 = n, r14 = n*8
 *   rcx = v1, r9 = v2
 *   rax = j
 * ==================================================================== */
    mov     S_A(%rbp),  %r12
    mov     S_N(%rbp),  %r13
    mov     S_NB(%rbp), %r14
    mov     S_V1(%rbp), %rcx
    mov     S_V2(%rbp), %r9
    mov     S_U1(%rbp), %rdx
    mov     S_U2(%rbp), %r8
    xor     %rbx, %rbx

.Lp1_i:
    vbroadcastsd (%rdx,%rbx,8), %ymm0   /* u1[i] */
    vbroadcastsd (%r8,%rbx,8),  %ymm1   /* u2[i] */
    xor     %rax, %rax                  /* j = 0 */

    mov     %r13, %r10
    and     $-4, %r10                   /* n & ~3 */
    test    %r10, %r10
    je      .Lp1_tail

.Lp1_j4:
    vmovupd (%rcx,%rax,8), %ymm2        /* v1[j..] */
    vmovupd (%r9,%rax,8),  %ymm3        /* v2[j..] */
    vmovupd (%r12,%rax,8), %ymm4        /* A[i][j..] */
    vfmadd231pd %ymm0, %ymm2, %ymm4     /* += u1[i]*v1 */
    vfmadd231pd %ymm1, %ymm3, %ymm4     /* += u2[i]*v2 */
    vmovupd %ymm4, (%r12,%rax,8)
    add     $4, %rax
    cmp     %r10, %rax
    jb      .Lp1_j4

.Lp1_tail:
    cmp     %r13, %rax
    jae     .Lp1_i_next
.Lp1_j1:
    vmovsd  (%rcx,%rax,8), %xmm2
    vmovsd  (%r9,%rax,8),  %xmm3
    vmovsd  (%r12,%rax,8), %xmm4
    vfmadd231sd %xmm0, %xmm2, %xmm4
    vfmadd231sd %xmm1, %xmm3, %xmm4
    vmovsd  %xmm4, (%r12,%rax,8)
    add     $1, %rax
    cmp     %r13, %rax
    jb      .Lp1_j1

.Lp1_i_next:
    add     %r14, %r12                  /* next row */
    add     $1, %rbx
    cmp     %r13, %rbx
    jb      .Lp1_i

/* ====================================================================
 * Phase 2:  x[i] += beta * A[j][i] * y[j]   (i.e. x += beta * A^T * y)
 *
 * Loop over j (rows of A) in the outer loop so the inner loop walks a
 * contiguous row and accumulates into x[] vectorially:
 *      for j: s = beta*y[j];  for i: x[i] += s * A[j][i]
 *
 *   r12 = row pointer, rbx = j, r13 = n, r14 = n*8
 *   rsi = x, rdi = y
 * ==================================================================== */
    mov     S_A(%rbp), %r12
    mov     S_X(%rbp), %rsi
    mov     S_Y(%rbp), %rdi
    xor     %rbx, %rbx

    mov     %r13, %r11
    and     $-4, %r11                   /* n & ~3 */

.Lp2_j:
    vbroadcastsd (%rdi,%rbx,8), %ymm0   /* y[j] */
    vmulpd  %ymm15, %ymm0, %ymm0        /* beta*y[j] */
    xor     %rax, %rax
    test    %r11, %r11
    je      .Lp2_tail

.Lp2_i4:
    vmovupd (%r12,%rax,8), %ymm1        /* A[j][i..] */
    vmovupd (%rsi,%rax,8), %ymm2        /* x[i..] */
    vfmadd231pd %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)
    add     $4, %rax
    cmp     %r11, %rax
    jb      .Lp2_i4

.Lp2_tail:
    cmp     %r13, %rax
    jae     .Lp2_j_next
.Lp2_i1:
    vmovsd  (%r12,%rax,8), %xmm1
    vmovsd  (%rsi,%rax,8), %xmm2
    vfmadd231sd %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)
    add     $1, %rax
    cmp     %r13, %rax
    jb      .Lp2_i1

.Lp2_j_next:
    add     %r14, %r12
    add     $1, %rbx
    cmp     %r13, %rbx
    jb      .Lp2_j

/* ====================================================================
 * Phase 3:  x[i] += z[i]
 *   rsi = x, rdi = z
 * ==================================================================== */
    mov     S_X(%rbp), %rsi
    mov     S_Z(%rbp), %rdi
    xor     %rax, %rax
    test    %r11, %r11
    je      .Lp3_tail
.Lp3_4:
    vmovupd (%rsi,%rax,8), %ymm0
    vaddpd  (%rdi,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rax,8)
    add     $4, %rax
    cmp     %r11, %rax
    jb      .Lp3_4
.Lp3_tail:
    cmp     %r13, %rax
    jae     .Lp4_setup
.Lp3_1:
    vmovsd  (%rsi,%rax,8), %xmm0
    vaddsd  (%rdi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rax,8)
    add     $1, %rax
    cmp     %r13, %rax
    jb      .Lp3_1

/* ====================================================================
 * Phase 4:  w[i] += alpha * A[i][j] * x[j]   (w += alpha * A * x)
 *
 * Row-wise dot product, 4 accumulators over the inner loop.
 *   r12 = row ptr, rbx = i, rsi = x, r15 = w
 * ==================================================================== */
.Lp4_setup:
    mov     S_A(%rbp), %r12
    mov     S_X(%rbp), %rsi
    mov     S_W(%rbp), %r15
    xor     %rbx, %rbx

.Lp4_i:
    vxorpd  %ymm0, %ymm0, %ymm0         /* vector accumulator */
    vxorpd  %xmm3, %xmm3, %xmm3         /* scalar accumulator */
    xor     %rax, %rax
    test    %r11, %r11
    je      .Lp4_tail

.Lp4_j4:
    vmovupd (%r12,%rax,8), %ymm1        /* A[i][j..] */
    vmovupd (%rsi,%rax,8), %ymm2        /* x[j..] */
    vfmadd231pd %ymm1, %ymm2, %ymm0
    add     $4, %rax
    cmp     %r11, %rax
    jb      .Lp4_j4

.Lp4_tail:
    cmp     %r13, %rax
    jae     .Lp4_reduce
.Lp4_j1:
    vmovsd  (%r12,%rax,8), %xmm1
    vmovsd  (%rsi,%rax,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm3
    add     $1, %rax
    cmp     %r13, %rax
    jb      .Lp4_j1

.Lp4_reduce:
    /* horizontal sum of ymm0 -> xmm0, plus xmm3 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0         /* total dot product */

    vmulsd  %xmm14, %xmm0, %xmm0        /* alpha * dot */
    vaddsd  (%r15,%rbx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rbx,8)

    add     %r14, %r12
    add     $1, %rbx
    cmp     %r13, %rbx
    jb      .Lp4_i

.Lepilogue:
    vzeroupper
    lea     -40(%rbp), %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
