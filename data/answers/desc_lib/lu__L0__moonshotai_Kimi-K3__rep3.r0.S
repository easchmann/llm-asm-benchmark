/* lu.S
 *
 * long lu(long n, double *A, long *ipiv)
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = A (n x n, row-major), rdx = ipiv, return value in rax.
 *
 * Unblocked LU factorization with partial pivoting.
 * Register use:
 *   rbx = k          r12 = info        r13 = p
 *   r14 = 8*n (row stride in bytes)
 *   r15 = &A[k*n]    rbp = 8*(n-k-1) (bytes of trailing row segment)
 *   rax, rcx, r8-r11 = scratch
 */

    .text
    .p2align 4
    .globl  lu
    .type   lu, @function
lu:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14
    shlq    $3, %r14                    /* r14 = row stride = 8*n */
    movq    %rsi, %r15                  /* r15 = &A[k*n], k = 0 */
    xorq    %rbx, %rbx                  /* k = 0 */
    xorq    %r12, %r12                  /* info = 0 */

.Lk_loop:
    cmpq    %rdi, %rbx
    jge     .Ldone

    /* ------- pivot search: p = argmax_{i>=k} |A[i][k]| ------- */
    vmovsd  (%r15,%rbx,8), %xmm1
    vandpd  .LCabs(%rip), %xmm1, %xmm1  /* best = |A[k][k]| */
    movq    %rbx, %r13                  /* p = k */
    movq    %rbx, %rcx
    incq    %rcx                        /* i = k+1 */
    leaq    (%r15,%rbx,8), %rax
    addq    %r14, %rax                  /* rax = &A[k+1][k] */
.Lpiv_loop:
    cmpq    %rdi, %rcx
    jge     .Lpiv_done
    vmovsd  (%rax), %xmm0
    vandpd  .LCabs(%rip), %xmm0, %xmm0
    vcomisd %xmm1, %xmm0                /* |A[i][k]|  vs  best */
    jbe     .Lpiv_next                  /* not strictly greater: keep p */
    vmovapd %xmm0, %xmm1
    movq    %rcx, %r13                  /* p = i */
.Lpiv_next:
    addq    %r14, %rax
    incq    %rcx
    jmp     .Lpiv_loop
.Lpiv_done:

    movq    %r13, (%rdx,%rbx,8)         /* ipiv[k] = p */

    /* ------- test A[p][k] != 0.0 (bit test: (bits<<1) != 0) ------- */
    movq    %r13, %rax
    imulq   %r14, %rax                  /* p * n * 8 */
    leaq    (%rsi,%rax), %r8            /* r8 = &A[p*n] (row p) */
    leaq    (%rax,%rbx,8), %rax
    movq    (%rsi,%rax), %r10           /* bits of A[p*n+k] */
    addq    %r10, %r10                  /* zero iff pivot is +-0.0 */
    jz      .Lzero_pivot

    /* ------- swap rows k and p if p != k ------- */
    cmpq    %rbx, %r13
    je      .Lno_swap
    movq    %rdi, %rcx                  /* remaining doubles */
    xorq    %rax, %rax                  /* byte offset */
.Lswap_v:
    cmpq    $4, %rcx
    jl      .Lswap_s_t
    vmovupd (%r15,%rax), %ymm0
    vmovupd (%r8,%rax), %ymm1
    vmovupd %ymm1, (%r15,%rax)
    vmovupd %ymm0, (%r8,%rax)
    addq    $32, %rax
    subq    $4, %rcx
    jmp     .Lswap_v
.Lswap_s_t:
    testq   %rcx, %rcx
    jz      .Lno_swap
.Lswap_s:
    vmovsd  (%r15,%rax), %xmm0
    vmovsd  (%r8,%rax), %xmm1
    vmovsd  %xmm1, (%r15,%rax)
    vmovsd  %xmm0, (%r8,%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .Lswap_s
.Lno_swap:

    /* ------- A[i][k] /= A[k][k] for i = k+1 .. n-1 ------- */
    vmovsd  (%r15,%rbx,8), %xmm2        /* divisor = A[k][k] */
    leaq    (%r15,%rbx,8), %r9
    addq    %r14, %r9                   /* r9 = &A[k+1][k] */
    movq    %rbx, %rcx
    incq    %rcx                        /* i = k+1 */
.Ldiv_loop:
    cmpq    %rdi, %rcx
    jge     .Lupdate
    vmovsd  (%r9), %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    addq    %r14, %r9
    incq    %rcx
    jmp     .Ldiv_loop

.Lzero_pivot:
    testq   %r12, %r12
    jnz     .Lupdate
    leaq    1(%rbx), %r12               /* info = k+1 */

    /* ------- trailing update:
       A[i][j] -= A[i][k] * A[k][j],  i,j = k+1 .. n-1  ------- */
.Lupdate:
    movq    %rdi, %rbp
    subq    %rbx, %rbp
    decq    %rbp
    shlq    $3, %rbp                    /* rbp = 8*(n-k-1) */
    leaq    8(%r15,%rbx,8), %rax        /* rax = &A[k][k+1] (fixed) */
    movq    %rbx, %rcx
    incq    %rcx                        /* i = k+1 */
    movq    %r15, %r8
    addq    %r14, %r8                   /* r8 = &A[i*n] */
.Li_loop:
    cmpq    %rdi, %rcx
    jge     .Lk_next
    leaq    8(%r8,%rbx,8), %r9          /* r9 = &A[i][k+1] */
    vbroadcastsd (%r8,%rbx,8), %ymm2    /* aik = A[i][k] */
    xorq    %r11, %r11                  /* byte offset */
    .p2align 4
.Lj_v8:
    movq    %rbp, %r10
    subq    %r11, %r10                  /* remaining bytes */
    cmpq    $64, %r10
    jl      .Lj_v4_t
    vmovupd (%rax,%r11), %ymm0
    vmovupd 32(%rax,%r11), %ymm1
    vmovupd (%r9,%r11), %ymm3
    vmovupd 32(%r9,%r11), %ymm4
    vmulpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm2, %ymm1, %ymm1
    vsubpd  %ymm0, %ymm3, %ymm3
    vsubpd  %ymm1, %ymm4, %ymm4
    vmovupd %ymm3, (%r9,%r11)
    vmovupd %ymm4, 32(%r9,%r11)
    addq    $64, %r11
    jmp     .Lj_v8
.Lj_v4_t:
    cmpq    $32, %r10
    jl      .Lj_s_t
    vmovupd (%rax,%r11), %ymm0
    vmovupd (%r9,%r11), %ymm3
    vmulpd  %ymm2, %ymm0, %ymm0
    vsubpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r9,%r11)
    addq    $32, %r11
.Lj_s_t:
    cmpq    %rbp, %r11
    jge     .Lj_done
.Lj_s:
    vmovsd  (%rax,%r11), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  (%r9,%r11), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9,%r11)
    addq    $8, %r11
    cmpq    %rbp, %r11
    jl      .Lj_s
.Lj_done:
    addq    %r14, %r8
    incq    %rcx
    jmp     .Li_loop

.Lk_next:
    incq    %rbx
    addq    %r14, %r15
    jmp     .Lk_loop

.Ldone:
    movq    %r12, %rax                  /* return info */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   lu, .-lu

    .section .rodata
    .p2align 4
.LCabs:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
