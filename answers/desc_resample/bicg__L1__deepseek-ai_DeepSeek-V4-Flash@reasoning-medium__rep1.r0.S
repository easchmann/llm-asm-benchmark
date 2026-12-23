/* bicg: void bicg(long m, long n, const double *A, double *s, double *q,
                   const double *p, const double *r) */
    .text
    .globl bicg
    .type bicg, @function
bicg:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save arguments in callee-saved registers */
    movq %rdi, %rbx          /* m */
    movq %rsi, %r12          /* n */
    movq %rdx, %r13          /* A */
    movq %rcx, %r14          /* s */
    movq %r8,  %r15          /* q */
    /* r9 = p (caller‑saved, we do not call) */
    movq 16(%rbp), %r8       /* r */

    /* Zero out s[0..m-1] */
    xorps %xmm0, %xmm0
    movq  %rbx, %rcx
    movq  %r14, %rdi
    testq %rcx, %rcx
    jz    .Lzero_done
.Lzero_loop:
    movsd %xmm0, (%rdi)
    addq  $8, %rdi
    decq  %rcx
    jnz   .Lzero_loop
.Lzero_done:

    /* Outer loop over rows i = 0..n-1 */
    xorq %r11, %r11          /* i = 0 */
.Lrow_loop:
    testq %r12, %r12
    jle   .Ldone

    /* Compute pointer to Arow = A + i*m */
    movq  %r11, %rax
    imulq %rbx, %rax
    shlq  $3, %rax
    leaq  (%r13,%rax), %r10  /* Arow */

    /* Load ri = r[i] */
    movq  %r11, %rax
    shlq  $3, %rax
    movsd (%r8,%rax), %xmm5   /* ri */
    vbroadcastsd (%r8,%rax), %ymm4  /* ri broadcast for vector loop */

    /* Initialize vector accumulator to zero */
    vxorpd %ymm0, %ymm0, %ymm0

    /* Vector loop over columns j = 0,4,8,... while j <= m-4 */
    xorq %rcx, %rcx          /* j = 0 */
    movq %rbx, %rax
    subq $4, %rax            /* rax = m-4 */
    movq %r9, %rsi           /* p pointer */
    movq %r14, %rdx          /* s pointer */
    movq %r10, %rdi          /* Arow pointer */

.Lvec_loop:
    cmp %rax, %rcx
    jg  .Lvec_end

    /* a = Arow[j..j+3] */
    vmovupd (%rdi), %ymm1
    /* pv = p[j..j+3] */
    vmovupd (%rsi), %ymm2
    /* acc += a * pv */
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    /* s[j..j+3] += ri * a */
    vmovupd (%rdx), %ymm2
    vmulpd %ymm4, %ymm1, %ymm3
    vaddpd %ymm2, %ymm3, %ymm2
    vmovupd %ymm2, (%rdx)

    /* Advance pointers by 4 doubles */
    addq $32, %rdi
    addq $32, %rsi
    addq $32, %rdx
    addq $4, %rcx
    jmp  .Lvec_loop

.Lvec_end:
    /* Horizontal reduction of acc (ymm0) */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0       /* xmm0 = low + high (two sums) */
    vpermilpd $1, %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0       /* xmm0[0] = total sum */

    /* Scalar tail for remaining columns (j < m) */
    cmp %rbx, %rcx
    jge .Lrow_done
.Ltail_loop:
    movq  %rcx, %rax
    shlq  $3, %rax
    movsd (%r10,%rax), %xmm1   /* a */
    movsd (%r9,%rax), %xmm2    /* p[j] */
    vmulsd %xmm2, %xmm1, %xmm3 /* a * p[j] */
    vaddsd %xmm3, %xmm0, %xmm0 /* sum += a * p[j] */

    movsd (%r14,%rax), %xmm6   /* s[j] */
    vmulsd %xmm5, %xmm1, %xmm7 /* ri * a */
    vaddsd %xmm6, %xmm7, %xmm6
    movsd %xmm6, (%r14,%rax)   /* s[j] = s[j] + ri * a */

    incq %rcx
    cmp  %rbx, %rcx
    jl   .Ltail_loop

.Lrow_done:
    /* Store q[i] = sum */
    movq  %r11, %rax
    shlq  $3, %rax
    movsd %xmm0, (%r15,%rax)

    incq %r11                 /* i++ */
    decq %r12                 /* n-- */
    jnz  .Lrow_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size bicg, .-bicg
