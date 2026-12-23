        .text
        .globl  heat3d
        .type   heat3d, @function

/* void heat3d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 */
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp

        /* number of half-steps (sweeps) = 2 * tsteps */
        leaq    (%rdi,%rdi), %rax
        movq    %rax, (%rsp)

        movq    %rdx, %r13              /* src base = A            */
        movq    %rcx, %r14              /* dst base = B            */

        movq    %rsi, %rbx
        shlq    $3, %rbx                /* rbx = +n*8   (j stride) */
        movq    %rsi, %r10
        imulq   %rsi, %r10
        shlq    $3, %r10                /* r10 = +n*n*8 (i stride) */
        movq    %rsi, %r11
        subq    $2, %r11                /* r11 = n-2 (trip counts) */

        movq    %rbx, %rsi
        negq    %rsi                    /* rsi = -n*8              */
        movq    %r10, %rdi
        negq    %rdi                    /* rdi = -n*n*8            */

        /* r12 = i stride - (n-2)*j stride : fixup after a j loop  */
        movq    %r11, %r12
        imulq   %rbx, %r12
        negq    %r12
        addq    %r10, %r12

        vbroadcastsd .LC_eighth(%rip), %ymm14

/* ---------------------------------------------------------------- */
.Lsweep:
        /* r8 = &src[1][1][1], r9 = &dst[1][1][1] */
        leaq    8(%r13,%rbx), %r8
        addq    %r10, %r8
        leaq    8(%r14,%rbx), %r9
        addq    %r10, %r9

        movq    %r11, %rbp              /* i = n-2 iterations */

.Li_loop:
        movq    %r11, %r15              /* j = n-2 iterations */

.Lj_loop:
        movq    %r8, %rax               /* src cursor */
        movq    %r9, %rdx               /* dst cursor */
        movq    %r11, %rcx              /* k = n-2 points */

        cmpq    $4, %rcx
        jl      .Lk_tail

        .p2align 4
.Lk_vec:
        vmovupd (%rax), %ymm0                   /* c                */
        vaddpd  %ymm0, %ymm0, %ymm1             /* 2*c              */

        vmovupd (%rax,%r10), %ymm2              /* A[i+1][j][k]     */
        vsubpd  %ymm1, %ymm2, %ymm2             /* -2c              */
        vaddpd  (%rax,%rdi), %ymm2, %ymm2       /* +A[i-1][j][k]    */
        vmulpd  %ymm14, %ymm2, %ymm2            /* *0.125           */

        vmovupd (%rax,%rbx), %ymm3              /* A[i][j+1][k]     */
        vsubpd  %ymm1, %ymm3, %ymm3
        vaddpd  (%rax,%rsi), %ymm3, %ymm3       /* +A[i][j-1][k]    */
        vmulpd  %ymm14, %ymm3, %ymm3

        vmovupd 8(%rax), %ymm4                  /* A[i][j][k+1]     */
        vsubpd  %ymm1, %ymm4, %ymm4
        vaddpd  -8(%rax), %ymm4, %ymm4          /* +A[i][j][k-1]    */
        vmulpd  %ymm14, %ymm4, %ymm4

        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm0, %ymm2, %ymm2             /* + c              */
        vmovupd %ymm2, (%rdx)

        addq    $32, %rax
        addq    $32, %rdx
        subq    $4, %rcx
        cmpq    $4, %rcx
        jge     .Lk_vec

.Lk_tail:
        testq   %rcx, %rcx
        jz      .Lj_next

        .p2align 4
.Lk_scalar:
        vmovsd  (%rax), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm1

        vmovsd  (%rax,%r10), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%rax,%rdi), %xmm2, %xmm2
        vmulsd  %xmm14, %xmm2, %xmm2

        vmovsd  (%rax,%rbx), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vaddsd  (%rax,%rsi), %xmm3, %xmm3
        vmulsd  %xmm14, %xmm3, %xmm3

        vmovsd  8(%rax), %xmm4
        vsubsd  %xmm1, %xmm4, %xmm4
        vaddsd  -8(%rax), %xmm4, %xmm4
        vmulsd  %xmm14, %xmm4, %xmm4

        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm4, %xmm2, %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx)

        addq    $8, %rax
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lk_scalar

.Lj_next:
        addq    %rbx, %r8
        addq    %rbx, %r9
        decq    %r15
        jnz     .Lj_loop

        addq    %r12, %r8               /* advance one i plane */
        addq    %r12, %r9
        decq    %rbp
        jnz     .Li_loop

        xchgq   %r13, %r14              /* swap src / dst */
        decq    (%rsp)
        jnz     .Lsweep

        vzeroupper
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata.cst8,"aM",@progbits,8
        .p2align 3
.LC_eighth:
        .double 0.125

        .section .note.GNU-stack,"",@progbits
