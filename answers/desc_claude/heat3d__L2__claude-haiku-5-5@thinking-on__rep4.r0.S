/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * One "step" = A->B sweep followed by B->A sweep. The sweep count is 2*tsteps,
 * alternating src/dst pointers. Interior points only; boundaries are never written.
 *
 * Register use (callee-saved registers are pushed/popped):
 *   r8  = n-2 (upper bound of interior indices)
 *   r9  = src base          r10 = dst base
 *   r11 = +row stride (n*8)  rcx = -row stride
 *   rbx = +plane stride (n*n*8)  rbp = -plane stride
 *   r12 = sweeps remaining
 *   r13 = i, r14 = j, r15 = k count remaining
 *   rsi = src pointer at (i,j,k), rdi = dst pointer at (i,j,k)
 *   xmm15 = 0.125 broadcast
 *
 * Inner loop processes two k values per iteration with SSE2 packed doubles,
 * with a scalar tail when (n-2) is odd.
 */

    .text
    .globl heat3d
    .type heat3d, @function

/* STENCIL ld, st : computes one (or two packed) output point(s).
 * ld/st are movupd/movupd for the packed loop, movsd/movsd for the tail. */
    .macro STENCIL ld, st
    \ld     (%rsi), %xmm0            /* c  = A(i,j,k)       */
    \ld     8(%rsi), %xmm1           /* r  = A(i,j,k+1)     */
    \ld     -8(%rsi), %xmm2          /* l  = A(i,j,k-1)     */
    \ld     (%rsi,%r11), %xmm3       /* jp = A(i,j+1,k)     */
    \ld     (%rsi,%rcx), %xmm4       /* jm = A(i,j-1,k)     */
    \ld     (%rsi,%rbx), %xmm5       /* ip = A(i+1,j,k)     */
    \ld     (%rsi,%rbp), %xmm6       /* im = A(i-1,j,k)     */
    movapd  %xmm0, %xmm7
    addpd   %xmm0, %xmm7             /* xmm7 = 2c           */
    addpd   %xmm6, %xmm5            /* ip + im             */
    subpd   %xmm7, %xmm5            /* Di = ip + im - 2c   */
    addpd   %xmm4, %xmm3            /* jp + jm             */
    subpd   %xmm7, %xmm3            /* Dj                  */
    addpd   %xmm2, %xmm1            /* r + l               */
    subpd   %xmm7, %xmm1            /* Dk                  */
    addpd   %xmm3, %xmm5            /* Di + Dj             */
    addpd   %xmm1, %xmm5            /* Di + Dj + Dk        */
    mulpd   %xmm15, %xmm5           /* 0.125 * (...)       */
    addpd   %xmm0, %xmm5            /* c + 0.125 * (...)   */
    \st     %xmm5, (%rdi)
    .endm

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    leaq    (%rdi,%rdi), %r12        /* sweeps = 2*tsteps    */
    movq    %rcx, %r10               /* dst = B              */
    movq    %rdx, %r9                /* src = A              */
    movq    %rsi, %r8
    subq    $2, %r8                  /* r8 = n-2             */
    leaq    (,%rsi,8), %r11          /* row stride = n*8     */
    movq    %rsi, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax                 /* plane = n*n*8        */
    movq    %rax, %rbx
    movq    %rbx, %rbp
    negq    %rbp                     /* -plane               */
    movq    %r11, %rcx
    negq    %rcx                     /* -row                 */

    movabsq $0x3FC0000000000000, %rax  /* 0.125 */
    movq    %rax, %xmm15
    unpcklpd %xmm15, %xmm15

.Lsweep:
    testq   %r12, %r12
    jz      .Ldone

    movq    $1, %r13                 /* i = 1 */
.Li_loop:
    cmpq    %r8, %r13
    jg      .Li_done

    movq    $1, %r14                 /* j = 1 */
.Lj_loop:
    cmpq    %r8, %r14
    jg      .Lj_done

    /* rax = (i*n + j)*n*8 */
    movq    %r13, %rax
    imulq   %rbx, %rax
    movq    %r14, %rdx
    imulq   %r11, %rdx
    addq    %rdx, %rax

    leaq    8(%r9,%rax), %rsi        /* src at (i,j,1) */
    leaq    8(%r10,%rax), %rdi       /* dst at (i,j,1) */
    movq    %r8, %r15                /* k count = n-2  */

.Lk_vec:
    cmpq    $2, %r15
    jl      .Lk_tail
    STENCIL movupd, movupd
    addq    $16, %rsi
    addq    $16, %rdi
    subq    $2, %r15
    jmp     .Lk_vec

.Lk_tail:
    testq   %r15, %r15
    jz      .Lk_done
    STENCIL movsd, movsd

.Lk_done:
    incq    %r14
    jmp     .Lj_loop

.Lj_done:
    incq    %r13
    jmp     .Li_loop

.Li_done:
    xchgq   %r9, %r10                /* swap src/dst         */
    decq    %r12
    jmp     .Lsweep

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d

    .section .note.GNU-stack,"",@progbits
