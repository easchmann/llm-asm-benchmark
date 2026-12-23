    .text
    .globl heat3d
    .type heat3d, @function

/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Each timestep performs two sweeps:  B = stencil(A), then A = stencil(B).
 *
 * dst[i][j][k] = 0.125*( src[i+1][j][k] + src[i-1][j][k]
 *                      + src[i][j+1][k] + src[i][j-1][k]
 *                      + src[i][j][k+1] + src[i][j][k-1] )
 *              + 0.25 * src[i][j][k]
 *
 * Vectorised over k with AVX (4 doubles per iteration) plus a scalar tail.
 * Only interior points 1 <= i,j,k <= n-2 are stored.
 */

heat3d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp

    test    %rdi, %rdi
    jle     .Lepi
    cmp     $3, %rsi
    jl      .Lepi

    /* stack frame:
     *   -8(%rbp)  : remaining tsteps
     *   -16(%rbp) : n
     *   -24(%rbp) : A
     *   -32(%rbp) : B
     *   -40(%rbp) : plane stride bytes = n*n*8
     *   -48(%rbp) : row   stride bytes = n*8
     *   -56(%rbp) : sweep flag (0 = A->B, 1 = B->A)
     *   -64(%rbp) : n-2
     */
    mov     %rdi, -8(%rbp)
    mov     %rsi, -16(%rbp)
    mov     %rdx, -24(%rbp)
    mov     %rcx, -32(%rbp)

    mov     %rsi, %rax
    imul    %rsi, %rax
    shl     $3, %rax
    mov     %rax, -40(%rbp)
    mov     %rsi, %rax
    shl     $3, %rax
    mov     %rax, -48(%rbp)
    mov     %rsi, %rax
    sub     $2, %rax
    mov     %rax, -64(%rbp)

    vbroadcastsd .Lc125(%rip), %ymm14      /* 0.125 */
    vbroadcastsd .Lc25(%rip),  %ymm15      /* 0.25  */

.Ltstep:
    movq    $0, -56(%rbp)

.Lsweep:
    mov     -24(%rbp), %r8          /* src */
    mov     -32(%rbp), %r9          /* dst */
    cmpq    $0, -56(%rbp)
    je      .Lno_swap
    mov     -32(%rbp), %r8
    mov     -24(%rbp), %r9
.Lno_swap:

    mov     -40(%rbp), %r13         /* plane stride */
    mov     -48(%rbp), %r12         /* row stride */

    mov     %r13, %rbx
    add     %r8, %rbx               /* src + 1 plane */
    mov     %r13, %r10
    add     %r9, %r10               /* dst + 1 plane */

    mov     -64(%rbp), %r11         /* i count */

.Li_loop:
    mov     %rbx, %rsi
    add     %r12, %rsi              /* src row (i,1) */
    mov     %r10, %rdi
    add     %r12, %rdi              /* dst row (i,1) */

    mov     -64(%rbp), %r14         /* j count */

.Lj_loop:
    mov     -64(%rbp), %rcx         /* k count = n-2 */
    xor     %rax, %rax

    mov     %rcx, %rdx
    and     $-4, %rdx
    shl     $3, %rdx                /* vector byte limit */
    test    %rdx, %rdx
    je      .Lk_tail_setup

.Lk_vec:
    vmovupd 8(%rsi,%rax), %ymm0             /* center */
    vmovupd (%rsi,%rax), %ymm1              /* k-1 */
    vmovupd 16(%rsi,%rax), %ymm2            /* k+1 */
    vaddpd  %ymm2, %ymm1, %ymm1

    mov     %rsi, %r15
    sub     %r12, %r15
    vmovupd 8(%r15,%rax), %ymm2             /* j-1 */
    vaddpd  %ymm2, %ymm1, %ymm1
    mov     %rsi, %r15
    add     %r12, %r15
    vmovupd 8(%r15,%rax), %ymm2             /* j+1 */
    vaddpd  %ymm2, %ymm1, %ymm1

    mov     %rsi, %r15
    sub     %r13, %r15
    vmovupd 8(%r15,%rax), %ymm2             /* i-1 */
    vaddpd  %ymm2, %ymm1, %ymm1
    mov     %rsi, %r15
    add     %r13, %r15
    vmovupd 8(%r15,%rax), %ymm2             /* i+1 */
    vaddpd  %ymm2, %ymm1, %ymm1

    vmulpd  %ymm14, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, 8(%rdi,%rax)

    add     $32, %rax
    cmp     %rdx, %rax
    jb      .Lk_vec

.Lk_tail_setup:
    mov     %rcx, %r15
    shl     $3, %r15
    cmp     %r15, %rax
    jae     .Lk_done

.Lk_tail:
    vmovsd  8(%rsi,%rax), %xmm0             /* center */
    vmovsd  (%rsi,%rax), %xmm1              /* k-1 */
    vaddsd  16(%rsi,%rax), %xmm1, %xmm1     /* k+1 */

    mov     %rsi, %rdx
    sub     %r12, %rdx
    vaddsd  8(%rdx,%rax), %xmm1, %xmm1      /* j-1 */
    mov     %rsi, %rdx
    add     %r12, %rdx
    vaddsd  8(%rdx,%rax), %xmm1, %xmm1      /* j+1 */

    mov     %rsi, %rdx
    sub     %r13, %rdx
    vaddsd  8(%rdx,%rax), %xmm1, %xmm1      /* i-1 */
    mov     %rsi, %rdx
    add     %r13, %rdx
    vaddsd  8(%rdx,%rax), %xmm1, %xmm1      /* i+1 */

    vmulsd  %xmm14, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 8(%rdi,%rax)

    add     $8, %rax
    cmp     %r15, %rax
    jb      .Lk_tail

.Lk_done:
    add     %r12, %rsi
    add     %r12, %rdi
    dec     %r14
    jnz     .Lj_loop

    add     %r13, %rbx
    add     %r13, %r10
    dec     %r11
    jnz     .Li_loop

    cmpq    $0, -56(%rbp)
    jne     .Lsweep_second_done
    movq    $1, -56(%rbp)
    jmp     .Lsweep

.Lsweep_second_done:
    decq    -8(%rbp)
    jnz     .Ltstep

.Lepi:
    vzeroupper
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.Lc125:  .double 0.125
.Lc25:   .double 0.25

    .section .note.GNU-stack,"",@progbits
