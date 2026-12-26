/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * A is n x m, row-major: A[i*m + j].
 * s (m elements) and q (n elements) are outputs, zeroed/filled here.
 *   q[i] = sum_j A[i][j]*p[j]
 *   s[j] = sum_i r[i]*A[i][j]
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI.
 * Uses only AVX (256-bit) + SSE2-scalar instructions, no FMA3/AVX-512.
 *
 * Register allocation:
 *   rbx = m            r13 = s base
 *   rbp = p base       r14 = q  (advances by one double per row)
 *   r15 = r  (advances) r10 = A (advances by one row per iteration)
 *   rdx = A row cursor, r9 = p cursor, rdi = s cursor, rcx = element counter
 *   rsi = row counter (n)
 */
    .text
    .globl bicg
    .type  bicg, @function
bicg:
    push %rbx
    push %rbp
    push %r13
    push %r14
    push %r15

    mov    %rdi, %rbx            /* m */
    mov    %rdx, %r10            /* A */
    mov    %rcx, %r13            /* s */
    mov    %r8,  %r14            /* q */
    mov    %r9,  %rbp            /* p */
    mov    48(%rsp), %r15        /* r: 7th arg, entry rsp+8, 5 pushes = 40 */

    /* ---------- zero s[0..m-1] ---------- */
    vpxor  %xmm0, %xmm0, %xmm0
    mov    %r13, %rdi
    mov    %rbx, %rcx
.Lzero_vec:
    cmp    $4, %rcx
    jb     .Lzero_tail
    vmovupd %ymm0, (%rdi)
    add    $32, %rdi
    sub    $4, %rcx
    jmp    .Lzero_vec
.Lzero_tail:
    test   %rcx, %rcx
    jz     .Lzero_done
.Lzero_tail_loop:
    vmovsd %xmm0, (%rdi)
    add    $8, %rdi
    dec    %rcx
    jne    .Lzero_tail_loop
.Lzero_done:

    /* ---------- row loop over i = 0..n-1 ---------- */
.Lrow_loop:
    /* ---- q[i] = sum_j A[i][j] * p[j] ---- */
    mov    %r10, %rdx            /* A row pointer   */
    mov    %rbp, %r9             /* p pointer       */
    mov    %rbx, %rcx            /* j = m           */
    vpxor  %xmm2, %xmm2, %xmm2   /* vector accumulator */
    vpxor  %xmm4, %xmm4, %xmm4   /* scalar tail accumulator */
.Ldot_vec:
    cmp    $4, %rcx
    jb     .Ldot_reduce
    vmovupd (%rdx), %ymm0        /* A[i][j..j+3] */
    vmovupd (%r9), %ymm1         /* p[j..j+3]    */
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2
    add    $32, %rdx
    add    $32, %r9
    sub    $4, %rcx
    jmp    .Ldot_vec
.Ldot_reduce:
    /* horizontal sum of the 4 accumulator lanes */
    vextractf128 $1, %ymm2, %xmm0
    vaddpd %xmm0, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2  /* both lanes == total */
.Ldot_tail:
    test   %rcx, %rcx
    jz     .Ldot_store
.Ldot_tail_loop:
    vmovsd (%rdx), %xmm0
    vmovsd (%r9), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm4, %xmm4
    add    $8, %rdx
    add    $8, %r9
    dec    %rcx
    jne    .Ldot_tail_loop
.Ldot_store:
    vaddsd %xmm4, %xmm2, %xmm2
    vmovsd %xmm2, (%r14)         /* q[i] */
    add    $8, %r14

    /* ---- s[j] += r[i] * A[i][j]   for all j ---- */
    vbroadcastsd (%r15), %ymm3   /* broadcast r[i] */
    add    $8, %r15
    mov    %r10, %rdx            /* A row pointer   */
    mov    %r13, %rdi            /* s pointer       */
    mov    %rbx, %rcx            /* j = m           */
.Ls_vec:
    cmp    $4, %rcx
    jb     .Ls_tail
    vmovupd (%rdx), %ymm0        /* A[i][j..j+3] */
    vmulpd %ymm3, %ymm0, %ymm0   /* r[i] * A row */
    vaddpd (%rdi), %ymm0, %ymm0  /* += s[j..j+3] */
    vmovupd %ymm0, (%rdi)
    add    $32, %rdx
    add    $32, %rdi
    sub    $4, %rcx
    jmp    .Ls_vec
.Ls_tail:
    test   %rcx, %rcx
    jz     .Ls_done
.Ls_tail_loop:
    vmulsd (%rdx), %xmm3, %xmm1  /* xmm1 = r[i] * A[i][j] */
    vaddsd (%rdi), %xmm1, %xmm1  /* xmm1 += s[j]          */
    vmovsd %xmm1, (%rdi)
    add    $8, %rdx
    add    $8, %rdi
    dec    %rcx
    jne    .Ls_tail_loop
.Ls_done:
    lea    (%r10, %rbx, 8), %r10 /* advance A to next row */
    dec    %rsi
    jne    .Lrow_loop

    pop    %r15
    pop    %r14
    pop    %r13
    pop    %rbp
    pop    %rbx
    ret

    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
