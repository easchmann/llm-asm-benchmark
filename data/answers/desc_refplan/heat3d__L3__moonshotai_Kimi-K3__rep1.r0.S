/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * System V: rdi = tsteps, rsi = n, rdx = A, rcx = B
 * Element (i,j,k) of an n x n x n array is at offset 8*((i*n + j)*n + k).
 *
 * Each of the 2*tsteps half-steps reads the source array (rdx) and writes
 * only the interior of the destination array (rcx); rdx/rcx are swapped
 * after every half-step.
 *
 * Register use inside the loops:
 *   rdi  half-steps remaining          rsi  8*n     (line stride)
 *   rdx  source base                   r15  8*n*n   (plane stride)
 *   rcx  destination base              r11  vector k bound = 1+((n-2)&-4)
 *   rax  centre source line (i,j)      r14  destination line (i,j)
 *   rbx  line (i-1,j)                  rbp  line (i+1,j)
 *   r12  line (i,j-1)                  r13  line (i,j+1)
 *   r8   i counter                     r9   j counter          r10  k
 * Stack slots (no calls are made, rsp stays fixed):
 *   0(%rsp)  delta to advance a line from (i, n-1) to (i+1, 1)
 *   8(%rsp)  n-1 (scalar k bound)
 *   16(%rsp) n-2 (i/j iteration count)
 *   ymm15    0.125 broadcast; ymm0-ymm4 / xmm0-xmm4 temporaries.
 */
    .text
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp

    addq    %rdi, %rdi              /* rdi = 2*tsteps half-steps */

    /* constants derived from n */
    movq    %rsi, %r15
    imulq   %rsi, %r15              /* n*n */
    shlq    $3, %r15                /* r15 = 8*n*n */
    leaq    -2(%rsi), %r8
    movq    %r8, 16(%rsp)           /* n-2 */
    leaq    -1(%rsi), %rax
    movq    %rax, 8(%rsp)           /* n-1 */
    movq    %r8, %r11
    andq    $-4, %r11
    addq    $1, %r11                /* r11 = 1 + ((n-2) & -4) */
    shlq    $3, %rsi                /* rsi = 8*n */
    movq    %r8, %rax
    imulq   %rsi, %rax              /* 8*n*(n-2) */
    negq    %rax
    addq    %r15, %rax
    movq    %rax, 0(%rsp)           /* delta: (i,n-1) -> (i+1,1) */

    vbroadcastsd .LC125(%rip), %ymm15

.Lhalf:                             /* rdx = source, rcx = destination */
    leaq    (%rdx,%r15), %rax       /* centre line of (i=1, j=1) */
    addq    %rsi, %rax
    leaq    (%rcx,%r15), %r14       /* matching destination line */
    addq    %rsi, %r14
    movq    16(%rsp), %r8           /* i-loop counter: n-2 */

.Li:
    movq    16(%rsp), %r9           /* j-loop counter: n-2 */
.Lj:
    movq    %rax, %rbx
    subq    %r15, %rbx              /* line (i-1, j) */
    leaq    (%rax,%r15), %rbp       /* line (i+1, j) */
    movq    %rax, %r12
    subq    %rsi, %r12              /* line (i, j-1) */
    leaq    (%rax,%rsi), %r13       /* line (i, j+1) */

    movl    $1, %r10d               /* k = 1 */
    cmpq    %r11, %r10
    jge     .Lscalar

    /* vector part: four k values per iteration */
.Lvec:
    vmovupd (%rax,%r10,8), %ymm0            /* c  */
    vaddpd  %ymm0, %ymm0, %ymm1             /* 2c */
    vmovupd (%rbp,%r10,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rbx,%r10,8), %ymm2, %ymm2     /* d_i */
    vmovupd (%r13,%r10,8), %ymm3
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%r12,%r10,8), %ymm3, %ymm3     /* d_j */
    vmovupd 8(%rax,%r10,8), %ymm4
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%rax,%r10,8), %ymm4, %ymm4   /* d_k */
    vmulpd  %ymm15, %ymm2, %ymm2            /* 0.125*d_i */
    vmulpd  %ymm15, %ymm3, %ymm3            /* 0.125*d_j */
    vmulpd  %ymm15, %ymm4, %ymm4            /* 0.125*d_k */
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0             /* c + 0.125*(d_i+d_j+d_k) */
    vmovupd %ymm0, (%r14,%r10,8)
    addq    $4, %r10
    cmpq    %r11, %r10
    jl      .Lvec

    /* scalar remainder: k < n-1 */
.Lscalar:
    cmpq    8(%rsp), %r10
    jge     .Lline_done
.Lscal:
    vmovsd  (%rax,%r10,8), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1
    vmovsd  (%rbp,%r10,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rbx,%r10,8), %xmm2, %xmm2
    vmovsd  (%r13,%r10,8), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%r12,%r10,8), %xmm3, %xmm3
    vmovsd  8(%rax,%r10,8), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%rax,%r10,8), %xmm4, %xmm4
    vmulsd  %xmm15, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm3, %xmm3
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%r10,8)
    addq    $1, %r10
    cmpq    8(%rsp), %r10
    jl      .Lscal

.Lline_done:
    addq    %rsi, %rax              /* next j line */
    addq    %rsi, %r14
    decq    %r9
    jnz     .Lj
    addq    0(%rsp), %rax           /* next i plane, back to j = 1 */
    addq    0(%rsp), %r14
    decq    %r8
    jnz     .Li

    movq    %rdx, %r8               /* swap source and destination */
    movq    %rcx, %rdx
    movq    %r8, %rcx
    decq    %rdi
    jnz     .Lhalf

    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    vzeroupper
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.LC125:
    .double 0.125
