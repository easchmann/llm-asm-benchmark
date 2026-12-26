/* call-id: 883702 */
/*
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * SysV AMD64 ABI:
 *   rdi = ni
 *   rsi = nj
 *   rdx = nk
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rcx = C
 *   r8  = A
 *   r9  = B
 */

    .text
    .globl gemm
    .type gemm, @function
gemm:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Save args into stable registers */
    movq    %rdi, %r10          /* ni */
    movq    %rsi, %r11          /* nj */
    movq    %rdx, %r12          /* nk */
    movq    %rcx, %r13          /* C */
    movq    %r8,  %r14          /* A */
    movq    %r9,  %r15          /* B */

    /* broadcast alpha, beta into ymm registers */
    vmovddup %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm2   /* ymm2 = alpha x4 */
    vmovddup %xmm1, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm3   /* ymm3 = beta x4 */

    testq   %r10, %r10
    jle     .Ldone
    testq   %r11, %r11
    jle     .Ldone
    testq   %r12, %r12
    jle     .Ldone

    /* row strides in bytes */
    leaq    (%r11,%r11,0), %rbx   /* unused placeholder */
    movq    %r11, %rbx
    shlq    $3, %rbx               /* rbx = nj*8 = row stride of C and B in bytes */

    movq    %r12, %rax
    shlq    $3, %rax               /* rax = nk*8 = row stride of A in bytes */

    xorq    %r9, %r9               /* i = 0 */

.Lrow_loop:
    /* pointer to C row i: Ci = C + i*nj */
    movq    %r9, %rdx
    imulq   %r11, %rdx
    leaq    (%r13,%rdx,8), %rbp    /* rbp = Ci */

    /* pointer to A row i: Ai = A + i*nk */
    movq    %r9, %rdx
    imulq   %r12, %rdx
    leaq    (%r14,%rdx,8), %r8     /* r8 = Ai (reused) */

    /* --- Step 1: C[i][j] = beta * C[i][j] for all j --- */
    xorq    %rcx, %rcx             /* j = 0 */
.Lscale_loop:
    movq    %r11, %rdx
    subq    %rcx, %rdx
    cmpq    $4, %rdx
    jl      .Lscale_tail

    vmovupd (%rbp,%rcx,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rbp,%rcx,8)
    addq    $4, %rcx
    jmp     .Lscale_loop

.Lscale_tail:
    cmpq    %r11, %rcx
    jge     .Lscale_done
    vmovsd  (%rbp,%rcx,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbp,%rcx,8)
    incq    %rcx
    jmp     .Lscale_tail
.Lscale_done:

    /* --- Step 2: for k in [0, nk): C[i][:] += alpha*A[i][k]*B[k][:] --- */
    xorq    %rdx, %rdx             /* k = 0 */
.Lk_loop:
    cmpq    %r12, %rdx
    jge     .Lk_done

    /* scalar A[i][k] */
    vmovsd  (%r8,%rdx,8), %xmm5
    /* a = alpha * A[i][k], broadcast to ymm */
    vmulsd  %xmm0, %xmm5, %xmm5
    vmovddup %xmm5, %xmm5
    vinsertf128 $1, %xmm5, %ymm5, %ymm5   /* ymm5 = a x4 */

    /* pointer to B row k: Bk = B + k*nj */
    leaq    (%r15), %rsi
    movq    %rdx, %rdi
    imulq   %r11, %rdi
    leaq    (%r15,%rdi,8), %rsi    /* rsi = Bk */

    xorq    %rcx, %rcx             /* j = 0 */
.Lj_loop:
    movq    %r11, %rdi
    subq    %rcx, %rdi
    cmpq    $4, %rdi
    jl      .Lj_tail

    vmovupd (%rbp,%rcx,8), %ymm6
    vmovupd (%rsi,%rcx,8), %ymm7
    vmulpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm6
    vmovupd %ymm6, (%rbp,%rcx,8)
    addq    $4, %rcx
    jmp     .Lj_loop

.Lj_tail:
    cmpq    %r11, %rcx
    jge     .Lj_done
    vmovsd  (%rbp,%rcx,8), %xmm6
    vmovsd  (%rsi,%rcx,8), %xmm7
    vmulsd  %xmm5, %xmm7, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm6
    vmovsd  %xmm6, (%rbp,%rcx,8)
    incq    %rcx
    jmp     .Lj_tail
.Lj_done:

    incq    %rdx
    jmp     .Lk_loop
.Lk_done:

    incq    %r9
    cmpq    %r10, %r9
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size gemm, .-gemm
