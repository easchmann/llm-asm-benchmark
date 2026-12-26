/* long lu(long n, double *A, long *ipiv)
 *
 *   rdi = n, rsi = A (row-major n x n), rdx = ipiv
 *   returns info in rax
 *
 * Register usage inside:
 *   rbx = n, rbp = A, r12 = ipiv, r13 = k, r14 = info, r15 = &A[k][k]
 *
 * Uses SSE2/AVX only (no FMA), so every arithmetic result is bit-identical
 * to the scalar C code.
 */
    .text
    .globl  lu
    .type   lu, @function
    .p2align 4
lu:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx              /* rbx = n                     */
    movq    %rsi, %rbp              /* rbp = A                     */
    movq    %rdx, %r12              /* r12 = ipiv                  */
    xorl    %r13d, %r13d            /* r13 = k = 0                 */
    xorl    %r14d, %r14d            /* r14 = info = 0              */

.Lk_loop:
    cmpq    %rbx, %r13
    jge     .Ldone

    /* r15 = &A[k][k] = A + 8*(k*n + k) */
    movq    %r13, %rax
    imulq   %rbx, %rax
    addq    %r13, %rax
    leaq    (%rbp,%rax,8), %r15

    /* ---- pivot search: p = first i>=k maximizing |A[i][k]| ---- */
    vmovsd  (%r15), %xmm0
    vandpd  .Labs(%rip), %xmm0, %xmm0   /* max = |A[k][k]|         */
    movq    %r13, %r9                   /* p = k                   */
    movq    %r15, %r10                  /* ptr = &A[k][k]          */
    movq    %r13, %r11                  /* i = k                   */
.Lpiv_loop:
    incq    %r11
    cmpq    %rbx, %r11
    jge     .Lpiv_done
    leaq    (%r10,%rbx,8), %r10         /* advance one row         */
    vmovsd  (%r10), %xmm1
    vandpd  .Labs(%rip), %xmm1, %xmm1   /* |A[i][k]|               */
    vucomisd %xmm0, %xmm1               /* |A[i][k]| vs max        */
    jbe     .Lpiv_loop                  /* strict > keeps 1st max  */
    vmovapd %xmm1, %xmm0                /* max = |A[i][k]|         */
    movq    %r11, %r9                   /* p = i                   */
    jmp     .Lpiv_loop
.Lpiv_done:
    movq    %r9, (%r12,%r13,8)          /* ipiv[k] = p             */

    /* r10 = &A[p][k] = &A[k][k] + 8*(p-k)*n */
    movq    %r9, %rax
    subq    %r13, %rax
    imulq   %rbx, %rax
    leaq    (%r15,%rax,8), %r10
    vmovsd  (%r10), %xmm2               /* xmm2 = pivot A[p][k]    */
    vxorpd  %xmm3, %xmm3, %xmm3
    vucomisd %xmm3, %xmm2
    jp      .Lpiv_nz                    /* NaN != 0.0, like C      */
    je      .Lpiv_zero
.Lpiv_nz:
    /* ---- swap rows k and p (all n columns), unless p == k ---- */
    cmpq    %r9, %r13
    je      .Lno_swap
    leaq    0(,%r13,8), %rcx            /* 8*k                     */
    movq    %r15, %rax
    subq    %rcx, %rax                  /* rax = &A[k][0]          */
    movq    %r10, %r11
    subq    %rcx, %r11                  /* r11 = &A[p][0]          */
    xorl    %ecx, %ecx                  /* j = 0                   */
    movq    %rbx, %rdx
    subq    $3, %rdx                    /* bound for 4-wide loop   */
.Lswap_vec:
    cmpq    %rdx, %rcx
    jge     .Lswap_sc
    vmovupd (%rax,%rcx,8), %ymm0
    vmovupd (%r11,%rcx,8), %ymm1
    vmovupd %ymm1, (%rax,%rcx,8)
    vmovupd %ymm0, (%r11,%rcx,8)
    addq    $4, %rcx
    jmp     .Lswap_vec
.Lswap_sc:
    cmpq    %rbx, %rcx
    jge     .Lno_swap
    vmovsd  (%rax,%rcx,8), %xmm0
    vmovsd  (%r11,%rcx,8), %xmm1
    vmovsd  %xmm1, (%rax,%rcx,8)
    vmovsd  %xmm0, (%r11,%rcx,8)
    incq    %rcx
    jmp     .Lswap_sc
.Lno_swap:
    /* ---- A[i][k] /= A[k][k] for i = k+1..n-1 (xmm2 = pivot) ---- */
    movq    %r15, %rax                  /* ptr = &A[k][k]          */
    movq    %r13, %rcx                  /* i = k                   */
.Lscale_loop:
    incq    %rcx
    cmpq    %rbx, %rcx
    jge     .Lupdate
    leaq    (%rax,%rbx,8), %rax         /* advance one row         */
    vmovsd  (%rax), %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    jmp     .Lscale_loop

.Lpiv_zero:
    testq   %r14, %r14
    jne     .Lupdate
    leaq    1(%r13), %r14               /* info = k + 1            */

    /* ---- trailing update: A[i][j] -= A[i][k]*A[k][j],
              i,j = k+1..n-1 (always executed) ----             */
.Lupdate:
    movq    %rbx, %r8
    subq    %r13, %r8
    decq    %r8                         /* r8 = m = n-k-1          */
    leaq    8(%r15), %r10               /* r10 = &A[k][k+1]        */
    movq    %r15, %r11                  /* walks to &A[i][k]       */
    movq    %r13, %rcx                  /* i = k                   */
.Lupd_i:
    incq    %rcx
    cmpq    %rbx, %rcx
    jge     .Lk_next
    leaq    (%r11,%rbx,8), %r11         /* r11 = &A[i][k]          */
    vbroadcastsd (%r11), %ymm0          /* ymm0 = aik = A[i][k]    */
    xorl    %edx, %edx                  /* j offset = 0            */
    movq    %r8, %rax
    subq    $3, %rax                    /* bound for 4-wide loop   */
.Lupd_vec:
    cmpq    %rax, %rdx
    jge     .Lupd_sc
    vmovupd (%r10,%rdx,8), %ymm1        /* A[k][j]               */
    vmulpd  %ymm0, %ymm1, %ymm1         /* aik * A[k][j]         */
    vmovupd 8(%r11,%rdx,8), %ymm2       /* A[i][j]               */
    vsubpd  %ymm1, %ymm2, %ymm2         /* A[i][j] - aik*A[k][j] */
    vmovupd %ymm2, 8(%r11,%rdx,8)
    addq    $4, %rdx
    jmp     .Lupd_vec
.Lupd_sc:
    cmpq    %r8, %rdx
    jge     .Lupd_i
    vmovsd  (%r10,%rdx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1         /* low lane = aik        */
    vmovsd  8(%r11,%rdx,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, 8(%r11,%rdx,8)
    incq    %rdx
    jmp     .Lupd_sc

.Lk_next:
    incq    %r13
    jmp     .Lk_loop

.Ldone:
    movq    %r14, %rax                  /* return info             */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   lu, .-lu

    .section .rodata
    .p2align 4
.Labs:
    .quad   0x7fffffffffffffff          /* fabs() mask for doubles */
    .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
