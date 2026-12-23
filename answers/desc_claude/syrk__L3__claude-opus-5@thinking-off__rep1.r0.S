    .text
    .globl syrk
    .type syrk, @function

/*
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 *   n   -> %rdi
 *   m   -> %rsi
 *   alpha-> %xmm0
 *   beta -> %xmm1
 *   C   -> %rdx   (n x n, row-major)
 *   A   -> %rcx   (n x m, row-major)
 *
 * For i = 0..n-1, j = 0..i:
 *     C[i*n+j] = beta*C[i*n+j] + alpha * sum_{k<m} A[i*m+k]*A[j*m+k]
 * Entries with j > i are untouched.
 */

syrk:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Lbeta_only_check

    vbroadcastsd %xmm0, %ymm14          /* alpha, 4x */
    vbroadcastsd %xmm1, %ymm15          /* beta,  4x */

    mov     %rdi, %r8                   /* n       */
    mov     %rsi, %r9                   /* m       */
    mov     %rdx, %r10                  /* C base  */
    mov     %rcx, %r11                  /* A base  */

    mov     %r9, %r9                    /* keep m  */
    xor     %r12, %r12                  /* i = 0   */

.Li_loop:
    /* rbx = &C[i][0] */
    mov     %r12, %rax
    imul    %r8, %rax
    lea     (%r10,%rax,8), %rbx

    /* r13 = &A[i][0] */
    mov     %r12, %rax
    imul    %r9, %rax
    lea     (%r11,%rax,8), %r13

    /* ---------- scale C[i][0..i] by beta ---------- */
    lea     1(%r12), %r14               /* cnt = i+1 */
    xor     %rax, %rax
    mov     %r14, %rcx
    and     $-4, %rcx
    jle     .Lsc_tail
.Lsc_vec:
    vmulpd  (%rbx,%rax,8), %ymm15, %ymm0
    vmovupd %ymm0, (%rbx,%rax,8)
    add     $4, %rax
    cmp     %rcx, %rax
    jl      .Lsc_vec
.Lsc_tail:
    cmp     %r14, %rax
    jge     .Lsc_done
.Lsc_one:
    vmulsd  (%rbx,%rax,8), %xmm15, %xmm0
    vmovsd  %xmm0, (%rbx,%rax,8)
    inc     %rax
    cmp     %r14, %rax
    jl      .Lsc_one
.Lsc_done:

    /* ---------- accumulate alpha*A[i]·A[j] for j = 0..i ---------- */
    xor     %r14, %r14                  /* j = 0 */
    mov     %r11, %r15                  /* &A[j][0] */

.Lj_pair:
    lea     1(%r14), %rax
    cmp     %r12, %rax
    jg      .Lj_one                     /* fewer than 2 j's left */

    /* rsi = &A[j+1][0] */
    mov     %r9, %rax
    shl     $3, %rax                    /* m*8 */
    lea     (%r15,%rax), %rsi

    vxorpd  %ymm4, %ymm4, %ymm4         /* acc for j   */
    vxorpd  %ymm5, %ymm5, %ymm5         /* acc for j+1 */

    xor     %rax, %rax                  /* k = 0 */
    mov     %r9, %rcx
    and     $-4, %rcx
    jle     .Lp_reduce
.Lp_vec:
    vmovupd (%r13,%rax,8), %ymm0        /* A[i][k..] */
    vmovupd (%r15,%rax,8), %ymm1        /* A[j][k..] */
    vmovupd (%rsi,%rax,8), %ymm2        /* A[j+1][k..] */
    vfmadd231pd %ymm0, %ymm1, %ymm4
    vfmadd231pd %ymm0, %ymm2, %ymm5
    add     $4, %rax
    cmp     %rcx, %rax
    jl      .Lp_vec
.Lp_reduce:
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm8         /* s0 */
    vextractf128 $1, %ymm5, %xmm0
    vaddpd  %xmm0, %xmm5, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm9         /* s1 */

    /* scalar tail over remaining k */
    cmp     %r9, %rax
    jge     .Lp_store
.Lp_rem:
    vmovsd  (%r13,%rax,8), %xmm0
    vmovsd  (%r15,%rax,8), %xmm1
    vmovsd  (%rsi,%rax,8), %xmm2
    vfmadd231sd %xmm0, %xmm1, %xmm8
    vfmadd231sd %xmm0, %xmm2, %xmm9
    inc     %rax
    cmp     %r9, %rax
    jl      .Lp_rem
.Lp_store:
    /* C[i][j..j+1] += alpha * [s0, s1] */
    vunpcklpd %xmm9, %xmm8, %xmm0       /* xmm0 = [s0, s1] */
    vmovupd (%rbx,%r14,8), %xmm1
    vfmadd231pd %xmm0, %xmm14, %xmm1    /* only low 128 bits of ymm14 used */
    vmovupd %xmm1, (%rbx,%r14,8)

    add     $2, %r14
    mov     %r9, %rax
    shl     $4, %rax                    /* 2*m*8 */
    add     %rax, %r15
    jmp     .Lj_pair

.Lj_one:
    cmp     %r12, %r14
    jg      .Lj_done

    vxorpd  %ymm4, %ymm4, %ymm4
    xor     %rax, %rax
    mov     %r9, %rcx
    and     $-4, %rcx
    jle     .Ls_reduce
.Ls_vec:
    vmovupd (%r13,%rax,8), %ymm0
    vmovupd (%r15,%rax,8), %ymm1
    vfmadd231pd %ymm0, %ymm1, %ymm4
    add     $4, %rax
    cmp     %rcx, %rax
    jl      .Ls_vec
.Ls_reduce:
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm8

    cmp     %r9, %rax
    jge     .Ls_store
.Ls_rem:
    vmovsd  (%r13,%rax,8), %xmm0
    vmovsd  (%r15,%rax,8), %xmm1
    vfmadd231sd %xmm0, %xmm1, %xmm8
    inc     %rax
    cmp     %r9, %rax
    jl      .Ls_rem
.Ls_store:
    vmulsd  %xmm14, %xmm8, %xmm8
    vaddsd  (%rbx,%r14,8), %xmm8, %xmm8
    vmovsd  %xmm8, (%rbx,%r14,8)

    inc     %r14
    mov     %r9, %rax
    shl     $3, %rax
    add     %rax, %r15
    jmp     .Lj_one

.Lj_done:
    inc     %r12
    cmp     %r8, %r12
    jl      .Li_loop
    jmp     .Lfini

/* m <= 0 can't happen per the spec (m >= 1), but if it did the
   product term is empty and only the beta scaling applies. */
.Lbeta_only_check:
    vbroadcastsd %xmm1, %ymm15
    mov     %rdi, %r8
    mov     %rdx, %r10
    xor     %r12, %r12
.Lbo_i:
    mov     %r12, %rax
    imul    %r8, %rax
    lea     (%r10,%rax,8), %rbx
    lea     1(%r12), %r14
    xor     %rax, %rax
.Lbo_j:
    vmulsd  (%rbx,%rax,8), %xmm15, %xmm0
    vmovsd  %xmm0, (%rbx,%rax,8)
    inc     %rax
    cmp     %r14, %rax
    jl      .Lbo_j
    inc     %r12
    cmp     %r8, %r12
    jl      .Lbo_i

.Lfini:
    vzeroupper
.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
