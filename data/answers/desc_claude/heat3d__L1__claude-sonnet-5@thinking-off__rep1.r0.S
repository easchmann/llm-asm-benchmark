/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * A, B: n x n x n row-major (last index fastest): index(i,j,k) = (i*n+j)*n+k
 *
 * SysV x86-64 calling convention:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 *
 * This file is self-contained: heat3d calls an internal helper heat3d_sweep
 * (not exported) which performs one Jacobi-style sweep: dst[interior] =
 * f(src), leaving boundaries of dst untouched (dst boundary already holds
 * correct fixed values from previous steps / initial state).
 *
 * No external functions are called.
 */

    .text

/* ---------------------------------------------------------------------
 * heat3d_sweep(src, dst, n)
 *   rdi = src pointer
 *   rsi = dst pointer
 *   rdx = n
 *
 * Computes, for all interior (i,j,k) with 1 <= i,j,k <= n-2:
 *   dst[i][j][k] = src[i][j][k]
 *      + 0.125*(src[i+1][j][k] - 2*src[i][j][k] + src[i-1][j][k])
 *      + 0.125*(src[i][j+1][k] - 2*src[i][j][k] + src[i][j-1][k])
 *      + 0.125*(src[i][j][k+1] - 2*src[i][j][k] + src[i][j][k-1])
 *
 * Uses AVX for the k-loop (4 doubles at a time) with a scalar remainder
 * (SSE2/x87-free scalar via scalar AVX instructions).
 * ---------------------------------------------------------------------
 */
    .type heat3d_sweep, @function
heat3d_sweep:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    /* 6 pushes = 48 bytes; rsp was 8 mod 16 at entry (post-call), now 0 mod 16 -> aligned */

    movq    %rdi, %r12       /* r12 = src */
    movq    %rsi, %r13       /* r13 = dst */
    movq    %rdx, %r14       /* r14 = n */

    cmpq    $3, %r14
    jl      .Lsweep_ret      /* n < 3: no interior points */

    movq    %r14, %r15
    imulq   %r14, %r15       /* r15 = n*n = plane stride, in elements */

    vbroadcastsd .Lconst_eighth(%rip), %ymm0   /* ymm0 = {0.125,0.125,0.125,0.125} */

    movq    %r14, %rbx
    subq    $2, %rbx         /* rbx = n-2 (inclusive upper bound for i, j, k) */

    movq    $1, %r8          /* r8 = i, loop 1..n-2 */
.Lsw_i:
    cmpq    %rbx, %r8
    jg      .Lsweep_ret

    movq    $1, %r9          /* r9 = j, loop 1..n-2 */
.Lsw_j:
    cmpq    %rbx, %r9
    jg      .Lsw_i_next

    /* linear index of (i,j,0): idx = (i*n + j)*n */
    movq    %r8, %r10
    imulq   %r14, %r10       /* i*n */
    addq    %r9, %r10        /* i*n + j */
    imulq   %r14, %r10       /* (i*n+j)*n */

    /* byte pointers for the row (i,j,*) in src and dst, and neighbor rows */
    leaq    (%r12,%r10,8), %rcx     /* rcx = &src[i][j][0]        (center row) */
    leaq    (%r13,%r10,8), %rdx     /* rdx = &dst[i][j][0] */

    leaq    (%rcx,%r15,8), %rsi     /* rsi = &src[i+1][j][0] */
    movq    %r15, %rax
    negq    %rax
    leaq    (%rcx,%rax,8), %rdi     /* rdi = &src[i-1][j][0] */

    leaq    (%rcx,%r14,8), %r11     /* r11 = &src[i][j+1][0] */
    movq    %r14, %rax
    negq    %rax
    leaq    (%rcx,%rax,8), %rbp     /* rbp = &src[i][j-1][0] */

    /* k loop: process 4 doubles at a time via AVX, k = 1 .. n-2 */
    movq    $1, %rax                /* rax = k */

.Lsw_k_vec:
    /* remaining = (n-2) - k + 1 = n-1-k */
    movq    %r14, %r8_unused        /* (not used; r8 still holds i, must not clobber!) */

    jmp .Lsw_k_vec_body

.Lsw_k_vec_body:
    /* compute how many k's remain in this row (inclusive): rem = rbx - k + 1 */
    movq    %rbx, %r10
    subq    %rax, %r10
    incq    %r10                    /* r10 = remaining count (>=1 at loop entry) */
    cmpq    $4, %r10
    jl      .Lsw_k_scalar

    /* load center and 4 neighbors, each 4 consecutive doubles starting at k */
    vmovupd (%rcx,%rax,8), %ymm1        /* center: src[i][j][k..k+3] */
    vmovupd (%rsi,%rax,8), %ymm2        /* src[i+1][j][k..k+3] */
    vmovupd (%rdi,%rax,8), %ymm3        /* src[i-1][j][k..k+3] */
    vmovupd (%r11,%rax,8), %ymm4        /* src[i][j+1][k..k+3] */
    vmovupd (%rbp,%rax,8), %ymm5        /* src[i][j-1][k..k+3] */
    /* k-neighbors: unaligned overlapping loads, offset by 1 element */
    vmovupd -8(%rcx,%rax,8), %ymm6      /* src[i][j][k-1..k+2] */
    vmovupd 8(%rcx,%rax,8), %ymm7       /* src[i][j][k+1..k+4] */

    /* sum_i = ymm2 + ymm3 - 2*ymm1 */
    vaddpd  %ymm2, %ymm3, %ymm8
    vaddpd  %ymm1, %ymm1, %ymm9
    vsubpd  %ymm9, %ymm8, %ymm8          /* ymm8 = (i+1)+(i-1) - 2*center */

    /* sum_j = ymm4 + ymm5 - 2*ymm1 */
    vaddpd  %ymm4, %ymm5, %ymm10
    vsubpd  %ymm9, %ymm10, %ymm10

    /* sum_k = ymm7(shifted +1) + ymm6(shifted -1) - 2*ymm1 */
    vaddpd  %ymm7, %ymm6, %ymm11
    vsubpd  %ymm9, %ymm11, %ymm11

    /* total extra = 0.125 * (sum_i + sum_j + sum_k) */
    vaddpd  %ymm10, %ymm8, %ymm12
    vaddpd  %ymm11, %ymm12, %ymm12
    vmulpd  %ymm0, %ymm12, %ymm12

    vaddpd  %ymm1, %ymm12, %ymm12        /* result = center + extra */

    vmovupd %ymm12, (%rdx,%rax,8)

    addq    $4, %rax
    jmp     .Lsw_k_vec_body

.Lsw_k_scalar:
    cmpq    %rbx, %rax
    jg      .Lsw_j_next

    vmovsd  (%rcx,%rax,8), %xmm1         /* center */
    vmovsd  (%rsi,%rax,8), %xmm2         /* i+1 */
    vmovsd  (%rdi,%rax,8), %xmm3         /* i-1 */
    vmovsd  (%r11,%rax,8), %xmm4         /* j+1 */
    vmovsd  (%rbp,%rax,8), %xmm5         /* j-1 */
    leaq    -8(%rcx,%rax,8), %r10        /* addr of k-1 */
    vmovsd  (%r10), %xmm6                /* k-1 */
    leaq    8(%rcx,%rax,8), %r10         /* addr of k+1 */
    vmovsd  (%r10), %xmm7                /* k+1 */

    vaddsd  %xmm2, %xmm3, %xmm8
    vaddsd  %xmm1, %xmm1, %xmm9
    vsubsd  %xmm9, %xmm8, %xmm8

    vaddsd  %xmm4, %xmm5, %xmm10
    vsubsd  %xmm9, %xmm10, %xmm10

    vaddsd  %xmm7, %xmm6, %xmm11
    vsubsd  %xmm9, %xmm11, %xmm11

    vaddsd  %xmm10, %xmm8, %xmm12
    vaddsd  %xmm11, %xmm12, %xmm12
    vmulsd  %xmm0, %xmm12, %xmm12
    vaddsd  %xmm1, %xmm12, %xmm12

    vmovsd  %xmm12, (%rdx,%rax,8)

    incq    %rax
    jmp     .Lsw_k_scalar

.Lsw_j_next:
    incq    %r9
    jmp     .Lsw_j

.Lsw_i_next:
    incq    %r8
    jmp     .Lsw_i

.Lsweep_ret:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size heat3d_sweep, .-heat3d_sweep


/* ---------------------------------------------------------------------
 * void heat3d(long tsteps, long n, double *A, double *B)
 * ---------------------------------------------------------------------
 */
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    cmpq    $1, %rdi
    jl      .Lheat_ret
    cmpq    $3, %rsi
    jl      .Lheat_ret

    movq    %rdi, %rbx        /* rbx = tsteps */
    movq    %rsi, %r12        /* r12 = n */
    movq    %rdx, %r13        /* r13 = A */
    movq    %rcx, %r14        /* r14 = B */

.Lheat_loop:
    cmpq    $0, %rbx
    jle     .Lheat_ret

    movq    %r13, %rdi
    movq    %r14, %rsi
    movq    %r12, %rdx
    call    heat3d_sweep       /* B <- f(A) */

    movq    %r14, %rdi
    movq    %r13, %rsi
    movq    %r12, %rdx
    call    heat3d_sweep       /* A <- f(B) */

    decq    %rbx
    jmp     .Lheat_loop

.Lheat_ret:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.Lconst_eighth:
    .double 0.125
