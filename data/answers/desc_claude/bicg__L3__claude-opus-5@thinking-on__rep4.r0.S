/* call-id: 370525 */
/* void bicg(long m, long n, const double *A, double *s, double *q,
             const double *p, const double *r)
 *
 *   for (j = 0; j < m; j++) s[j] = 0;
 *   for (i = 0; i < n; i++) {
 *       q[i] = 0;
 *       for (j = 0; j < m; j++) {
 *           s[j] += r[i] * A[i*m + j];
 *           q[i] += A[i*m + j] * p[j];
 *       }
 *   }
 *
 * Args: rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
 *       r = 8(%rsp) on entry.
 */

    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* 7th argument (r) : 8 + 48 bytes above current rsp */
    movq    56(%rsp), %r11          /* r   */

    testq   %rdi, %rdi
    jle     .Ldone                  /* defensive: m <= 0 */
    testq   %rsi, %rsi
    jle     .Ldone                  /* defensive: n <= 0 */

    movq    %rdi, %r10
    andq    $-4, %r10               /* m4 = m & ~3  */
    movq    %rdi, %r14
    andq    $-8, %r14               /* m8 = m & ~7  */
    movq    %rdi, %rbx
    shlq    $3, %rbx                /* row stride in bytes = m*8 */

/* ---------------- s[0..m-1] = 0 ---------------- */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax
.Lzero_vec:
    cmpq    %r10, %rax
    jge     .Lzero_tail
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    cmpq    %rdi, %rax
    jge     .Lzero_done
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lzero_tail
.Lzero_done:

/* ---------------- main loop over rows ---------------- */
    xorq    %r12, %r12              /* i = 0 */
    movq    %rdx, %r13              /* row pointer = A */

.Lrow:
    cmpq    %rsi, %r12
    jge     .Ldone

    vbroadcastsd (%r11,%r12,8), %ymm0       /* ymm0 = r[i] (all lanes) */
    vxorpd  %ymm1, %ymm1, %ymm1             /* q accumulator 0 */
    vxorpd  %ymm8, %ymm8, %ymm8             /* q accumulator 1 */
    xorq    %rax, %rax                      /* j = 0 */

/* -------- 8 doubles per iteration -------- */
.Lj8:
    cmpq    %r14, %rax
    jge     .Lj8_end

    vmovupd (%r13,%rax,8), %ymm2            /* A row chunk 0 */
    vmovupd 32(%r13,%rax,8), %ymm3          /* A row chunk 1 */
    vmovupd (%rcx,%rax,8), %ymm4            /* s chunk 0 */
    vmovupd 32(%rcx,%rax,8), %ymm5          /* s chunk 1 */

    vmulpd  %ymm0, %ymm2, %ymm6
    vmulpd  %ymm0, %ymm3, %ymm7
    vaddpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm7, %ymm5, %ymm5
    vmovupd %ymm4, (%rcx,%rax,8)
    vmovupd %ymm5, 32(%rcx,%rax,8)

    vmulpd  (%r9,%rax,8), %ymm2, %ymm2
    vmulpd  32(%r9,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm8, %ymm8

    addq    $8, %rax
    jmp     .Lj8
.Lj8_end:
    vaddpd  %ymm8, %ymm1, %ymm1

/* -------- 4 doubles per iteration -------- */
.Lj4:
    cmpq    %r10, %rax
    jge     .Lj4_end

    vmovupd (%r13,%rax,8), %ymm2
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm0, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    vmulpd  (%r9,%rax,8), %ymm2, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    addq    $4, %rax
    jmp     .Lj4
.Lj4_end:

/* -------- horizontal reduction of q accumulator -------- */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1             /* xmm1[0] = partial q[i] */

/* -------- scalar tail -------- */
.Lj1:
    cmpq    %rdi, %rax
    jge     .Lrow_end

    vmovsd  (%r13,%rax,8), %xmm2            /* A[i*m+j] */
    vmovsd  (%rcx,%rax,8), %xmm3            /* s[j] */
    vmulsd  %xmm0, %xmm2, %xmm4             /* r[i]*A */
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    vmulsd  (%r9,%rax,8), %xmm2, %xmm5      /* A*p[j] */
    vaddsd  %xmm5, %xmm1, %xmm1

    incq    %rax
    jmp     .Lj1

.Lrow_end:
    vmovsd  %xmm1, (%r8,%r12,8)             /* q[i] */
    addq    %rbx, %r13                      /* next row */
    incq    %r12
    jmp     .Lrow

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
