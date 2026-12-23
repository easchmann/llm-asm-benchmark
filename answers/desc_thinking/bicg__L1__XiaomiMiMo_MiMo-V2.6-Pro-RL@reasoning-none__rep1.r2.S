/* void bicg(long m, long n, const double *A,
 *           double *s, double *q,
 *           const double *p, const double *r);
 *
 * SysV x86-64: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 7th arg (r) on stack.
 */
    .text
    .globl bicg
    .type bicg, @function
bicg:
    pushq  %rbp
    pushq  %rbx
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15

    movq   56(%rsp), %rax          /* r (7th argument) */
    movq   %rdi, %r12              /* r12 = m */
    movq   %rsi, %r13              /* r13 = n */
    movq   %rdx, %r14              /* r14 = A base */
    movq   %rcx, %r15              /* r15 = s base */
    movq   %r8,  %rbx              /* rbx = q base */
    movq   %r9,  %rbp              /* rbp = p base */
    movq   %rax, %r8               /* r8  = r base */

    /* ================= Zero out s ================= */
    movq   %r15, %rdi
    movq   %r12, %rcx              /* m */
    vpxor  %ymm0, %ymm0, %ymm0
    movq   %rcx, %rax              /* rax = m */
    shrq   $2, %rcx
    jz     .Lz_tail
.Lz_loop:
    vmovupd %ymm0, (%rdi)
    addq   $32, %rdi
    decq   %rcx
    jnz    .Lz_loop
.Lz_tail:
    movq   %rax, %rcx
    andq   $3, %rcx
    jz     .Lz_done
.Lz_tail_loop:
    vmovsd %xmm0, (%rdi)
    addq   $8, %rdi
    decq   %rcx
    jnz    .Lz_tail_loop
.Lz_done:

    testq  %r13, %r13
    jz     .Ldone

.Lrow:
    /* ============ q[i] = sum_j A[i][j] * p[j] ============ */
    movq   %rbp, %rsi              /* p pointer */
    movq   %r14, %rdi              /* A row pointer */
    movq   %r12, %rcx              /* m */
    vpxor  %ymm2, %ymm2, %ymm2    /* 4-wide accumulator */
    vpxor  %ymm3, %ymm3, %ymm3    /* scalar accumulator (low) */
    movq   %rcx, %rax              /* rax = m */
    shrq   $2, %rcx
    jz     .Lqv_tail
.Lqv_loop:
    vmovupd (%rdi), %ymm0
    vmovupd (%rsi), %ymm1
    vmulpd %ymm1, %ymm0, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    addq   $32, %rdi
    addq   $32, %rsi
    decq   %rcx
    jnz    .Lqv_loop
.Lqv_tail:
    movq   %rax, %rcx
    andq   $3, %rcx
    jz     .Lqv_reduce
.Lqv_tail_loop:
    vmovsd (%rdi), %xmm0
    vmovsd (%rsi), %xmm1
    vmulsd %xmm1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    addq   $8, %rdi
    addq   $8, %rsi
    decq   %rcx
    jnz    .Lqv_tail_loop
.Lqv_reduce:
    vhaddpd %ymm2, %ymm2, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, (%rbx)
    addq   $8, %rbx                  /* advance q */

    /* ============ s[j] += r[i] * A[i][j] ============ */
    vbroadcastsd (%r8), %ymm4        /* ymm4 = r[i] (broadcast) */
    movq   %r14, %rdi                /* A row */
    movq   %r15, %rsi                /* s */
    movq   %r12, %rcx
    movq   %rcx, %rax
    shrq   $2, %rcx
    jz     .Lsv_tail
.Lsv_loop:
    vmovupd (%rsi), %ymm0
    vmovupd (%rdi), %ymm1
    vmulpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    addq   $32, %rsi
    addq   $32, %rdi
    decq   %rcx
    jnz    .Lsv_loop
.Lsv_tail:
    movq   %rax, %rcx
    andq   $3, %rcx
    jz     .Lsv_tail_done
.Lsv_tail_loop:
    vmovsd (%rsi), %xmm0
    vmovsd (%rdi), %xmm1
    vmulsd %xmm4, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi)
    addq   $8, %rsi
    addq   $8, %rdi
    decq   %rcx
    jnz    .Lsv_tail_loop
.Lsv_tail_done:

    /* ---- advance A and r pointers for next row ---- */
    leaq   (%r14, %rax, 8), %r14   /* A += m * 8 bytes */
    addq   $8, %r8                  /* r++ */

    decq   %r13
    jnz    .Lrow

.Ldone:
    vzeroupper
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp
    ret
    .size bicg, .-bicg
