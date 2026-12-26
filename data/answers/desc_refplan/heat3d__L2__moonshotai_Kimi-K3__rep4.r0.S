/* heat3d: tsteps steps of an explicit 3-D heat-equation stencil.
 *
 *   void heat3d(long tsteps, long n, double *A, double *B)
 *
 * Each step performs two half-steps:
 *   B = A + 0.125*(D_i A + D_j A + D_k A)
 *   A = B + 0.125*(D_i B + D_j B + D_k B)
 * on interior points 1 <= i,j,k <= n-2.  Boundaries are never written.
 *
 * Register allocation (System V AMD64):
 *   rdi  half-step counter, initialised to 2*tsteps
 *   rsi  n
 *   rdx  source array (A, then B, ... swapped each half-step)
 *   rcx  destination array
 *   r15  8*n*n      (bytes per i-plane)
 *   r8   i,  r9 j,  r10 k
 *   r11  end of k vector part = 1 + ((n-2) & -4)
 *   rax  source line (i,j,0)
 *   r14  destination line (i,j,0)
 *   rbx  line (i-1,j,0)      rbp  line (i+1,j,0)
 *   r12  line (i,j-1,0)      r13  line (i,j+1,0)
 *   (%rsp) holds n-1 (loop bound for i, j and the k scalar part)
 *   ymm15 = 0.125 broadcast
 */

    .section .rodata
    .p2align 3
.LC125:
    .double 0.125

    .text
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    addq    %rdi, %rdi              /* rdi = 2*tsteps half-steps */

    movq    %rsi, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15                /* r15 = 8*n*n */

    leaq    -2(%rsi), %rax
    andq    $-4, %rax
    addq    $1, %rax
    movq    %rax, %r11              /* r11 = 1 + ((n-2) & -4) */

    leaq    -1(%rsi), %rax
    movq    %rax, (%rsp)            /* (%rsp) = n-1 */

    vbroadcastsd .LC125(%rip), %ymm15

.Lhalf_loop:
    movq    $1, %r8                 /* i = 1 */
.Li_loop:
    cmpq    (%rsp), %r8
    jge     .Li_done                /* while i < n-1 */
    movq    $1, %r9                 /* j = 1 */
.Lj_loop:
    cmpq    (%rsp), %r9
    jge     .Lj_done                /* while j < n-1 */

    /* line pointers for (i,j): element index (i*n+j)*n */
    movq    %r8, %rax
    imulq   %rsi, %rax
    addq    %r9, %rax
    imulq   %rsi, %rax              /* rax = (i*n+j)*n */
    leaq    (%rcx,%rax,8), %r14     /* dst line */
    leaq    (%rdx,%rax,8), %rax     /* src line */

    movq    %rax, %rbx
    subq    %r15, %rbx              /* line (i-1,j) */
    leaq    (%rax,%r15), %rbp       /* line (i+1,j) */
    movq    %rsi, %r12
    negq    %r12
    leaq    (%rax,%r12,8), %r12     /* line (i,j-1) = rax - 8*n */
    leaq    (%rax,%rsi,8), %r13     /* line (i,j+1) = rax + 8*n */

    movq    $1, %r10                /* k = 1 */

    /* ---- vector part: 4 k-points per iteration, while k < r11 ---- */
.Lkvec:
    cmpq    %r11, %r10
    jge     .Lkvec_done

    vmovupd (%rax,%r10,8), %ymm0    /* c = centre */
    vaddpd  %ymm0, %ymm0, %ymm1     /* 2c */

    vmovupd (%rbp,%r10,8), %ymm2    /* d_i: (i+1) - 2c + (i-1) */
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rbx,%r10,8), %ymm2, %ymm2

    vmovupd (%r13,%r10,8), %ymm3    /* d_j: (j+1) - 2c + (j-1) */
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%r12,%r10,8), %ymm3, %ymm3

    vmovupd 8(%rax,%r10,8), %ymm4   /* d_k: (k+1) - 2c + (k-1) */
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%rax,%r10,8), %ymm4, %ymm4

    vaddpd  %ymm3, %ymm2, %ymm2     /* (d_i + d_j) */
    vaddpd  %ymm4, %ymm2, %ymm2     /*          + d_k */
    vmulpd  %ymm15, %ymm2, %ymm2    /* * 0.125 */
    vaddpd  %ymm0, %ymm2, %ymm2     /* + c */
    vmovupd %ymm2, (%r14,%r10,8)

    addq    $4, %r10
    jmp     .Lkvec
.Lkvec_done:

    /* ---- scalar part: remaining k, while k < n-1 ---- */
.Lkscalar:
    cmpq    (%rsp), %r10
    jge     .Lk_done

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

    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%r10,8)

    addq    $1, %r10
    jmp     .Lkscalar
.Lk_done:

    addq    $1, %r9
    jmp     .Lj_loop
.Lj_done:
    addq    $1, %r8
    jmp     .Li_loop
.Li_done:

    /* swap source and destination for the next half-step */
    xorq    %rcx, %rdx
    xorq    %rdx, %rcx
    xorq    %rcx, %rdx

    subq    $1, %rdi
    jne     .Lhalf_loop

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
    .size   heat3d, .-heat3d

    .section .note.GNU-stack,"",@progbits
