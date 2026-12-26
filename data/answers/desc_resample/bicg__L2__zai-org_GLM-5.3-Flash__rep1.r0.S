/* bicg: s = A^T r, q = A p
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * System V AMD64 ABI:
 *   %rdi = m, %rsi = n, %rdx = A, %rcx = s, %r8 = q, %r9 = p, stack arg r
 *
 * A is n x m row-major. For each row i we compute
 *   q[i]    = dot(row_i, p)
 *   s[0..m) += row_i * r[i]
 */

    .text
    .globl bicg
    .type bicg, @function
bicg:
    /* Fetch the 7th argument (pointer to r) before pushing anything:
       it sits at 8(%rsp) on entry (after the return address). */
    mov 8(%rsp), %r10

    push %rbx
    push %r12
    push %r13

    /* ---------------- zero s (m doubles at %rcx) ---------------- */
    vpxor %xmm0, %xmm0, %xmm0          /* ymm0 = 0 (VEX-128 zeroes upper) */
    mov %rcx, %r11
    mov %rdi, %rax
.Lzs4:
    cmp $4, %rax
    jb .Lzst
    vmovupd %ymm0, (%r11)
    sub $4, %rax
    add $32, %r11
    jmp .Lzs4
.Lzst:
    test %rax, %rax
    je .Lzsd
.Lzstl:
    vmovsd %xmm0, (%r11)
    add $8, %r11
    dec %rax
    jnz .Lzstl
.Lzsd:

    /* ---------------- main loop over rows ---------------- */
    mov %rsi, %rbx                     /* i = n */
.Lrow:
    vbroadcastsd (%r10), %ymm1         /* ymm1 = r[i] broadcast (AVX) */

    /* --- q[i] = dot(row_i, p) --- */
    vpxor %xmm2, %xmm2, %xmm2          /* ymm2 = 0 accumulator */
    mov %rdi, %rax                     /* j = m */
    mov %r9, %r11                      /* walk p */
    mov %r12, %r13                     /* walk row */
.Ld4:
    cmp $4, %rax
    jb .Ldt
    vmovupd (%r13), %ymm3              /* A row block */
    vmulpd (%r11), %ymm3, %ymm3        /* * p block */
    vaddpd %ymm3, %ymm2, %ymm2
    sub $4, %rax
    add $32, %r13
    add $32, %r11
    jmp .Ld4
.Ldt:
    test %rax, %rax
    je .Ldd
.Ldtl:
    vmovsd (%r13), %xmm3
    vmulsd (%r11), %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    add $8, %r13
    add $8, %r11
    dec %rax
    jnz .Ldtl
.Ldd:
    /* horizontal sum of ymm2 -> low lane of xmm2 */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2         /* lanes: s0+s2, s1+s3 */
    vpermilpd $1, %xmm2, %xmm3         /* swap lanes */
    vaddsd %xmm3, %xmm2, %xmm2         /* total */
    vmovsd %xmm2, (%r8)                /* q[i] */
    add $8, %r8                        /* next q */
    add $8, %r10                       /* next r */

    /* --- s[0..m) += row_i * r[i] --- */
    mov %rdi, %rax                     /* j = m */
    mov %rcx, %r11                     /* walk s */
    mov %r12, %r13                     /* walk row */
.Ls4:
    cmp $4, %rax
    jb .Lst
    vmovupd (%r13), %ymm3              /* A row block */
    vmulpd %ymm1, %ymm3, %ymm3         /* * r[i] */
    vaddpd (%r11), %ymm3, %ymm3        /* + s block */
    vmovupd %ymm3, (%r11)              /* store back */
    sub $4, %rax
    add $32, %r13
    add $32, %r11
    jmp .Ls4
.Lst:
    test %rax, %rax
    je .Lsd
.Lstl:
    vmovsd (%r13), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd (%r11), %xmm3, %xmm3
    vmovsd %xmm3, (%r11)
    add $8, %r13
    add $8, %r11
    dec %rax
    jnz .Lstl
.Lsd:
    lea (%r12,%rdi,8), %r12            /* advance row pointer by m doubles */
    dec %rbx
    jnz .Lrow

    pop %r13
    pop %r12
    pop %rbx
    ret
    .size bicg, .-bicg
