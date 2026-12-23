        .text
        .globl heat3d
        .type heat3d, @function

heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
        movq    %rdi, %r8       /* r8 = tsteps */
        imulq   $2, %r8         /* r8 = 2*tsteps (half-steps) */
        movq    %rsi, %r9       /* r9 = n */
        imulq   %r9, %r9        /* r9 = n*n */
        shlq    $3, %r9         /* r9 = 8 * n * n (bytes per i-plane) */
        movq    %r9, %r15       /* plane size in bytes */

        /* prepare vector end: r11 = 1 + ((n-2) & -4) */
        movq    %rsi, %r11
        subq    $2, %r11
        andq    $-4, %r11
        addq    $1, %r11

        /* load 0.125 into ymm15 */
        vbroadcastsd .Lc125(%rip), %ymm15

.Lhalfstep_loop:
        testq   %r8, %r8
        jz      .Ldone

        /* iterate i from 1 to n-2 */
        movq    $1, %r12        /* i = 1 */
.Li_loop:
        leaq    -2(%rsi), %r9
        cmpq    %r9, %r12
        jg      .Lnext_half

        /* compute base pointer for i-plane: rax = source + i*plane_size */
        movq    %r12, %rax
        imulq   %r15, %rax
        addq    %rdx, %rax      /* rax = source + i*plane_size */
        /* rax now points to (i, 0, 0) */

        /* i-1 and i+1 line pointers */
        movq    %rax, %rbx
        subq    %r15, %rbx      /* i-1 */
        movq    %rax, %rbp
        addq    %r15, %rbp      /* i+1 */

        /* iterate j from 1 to n-2 */
        movq    $1, %r9         /* j = 1 */
.Lj_loop:
        leaq    -2(%rsi), %r13
        cmpq    %r13, %r9
        jg      .Lnext_i

        /* compute current line pointer (i, j, 0) */
        movq    %r9, %r13
        imulq   %rsi, %r13      /* j*n */
        addq    %r13, %rax      /* rax = (i, j, 0) */

        /* destination line pointer */
        movq    %rax, %r14
        subq    %rdx, %r14      /* offset from source */
        addq    %rcx, %r14      /* dest = rcx + offset */

        /* j-1 and j+1 line pointers */
        movq    %rax, %r13
        movq    %rsi, %r10
        shlq    $3, %r10        /* 8*n */
        subq    %r10, %r13      /* j-1 */
        leaq    (%rax,%r10), %r10 /* j+1 */

        /* k loop: from k=1 to n-2 inclusive */
        movq    $1, %rcx        /* k = 1 */

        /* vector part: while k < r11 step 4 */
.Lk_vector:
        cmpq    %r11, %rcx
        jge     .Lk_scalar_loop

        vmovupd (%rax,%rcx,8), %ymm0        /* centre */
        vmovupd (%rbx,%rcx,8), %ymm1        /* i-1 */
        vmovupd (%rbp,%rcx,8), %ymm2        /* i+1 */
        vmovupd (%r13,%rcx,8), %ymm3        /* j-1 */
        vmovupd (%r10,%rcx,8), %ymm4        /* j+1 */
        vmovupd -8(%rax,%rcx,8), %ymm5      /* k-1 */
        vmovupd 8(%rax,%rcx,8), %ymm6       /* k+1 */

        /* d_i = (i+1) - 2*centre + (i-1) */
        vsubpd  %ymm0, %ymm2, %ymm2
        vsubpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm2, %ymm1

        /* d_j = (j+1) - 2*centre + (j-1) */
        vsubpd  %ymm0, %ymm4, %ymm4
        vsubpd  %ymm0, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm4, %ymm2

        /* d_k = (k+1) - 2*centre + (k-1) */
        vsubpd  %ymm0, %ymm6, %ymm6
        vsubpd  %ymm0, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm6, %ymm3

        /* sum d_i + d_j + d_k */
        vaddpd  %ymm1, %ymm2, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm1

        /* *0.125 */
        vmulpd  %ymm15, %ymm1, %ymm1

        /* + centre */
        vaddpd  %ymm0, %ymm1, %ymm0

        /* store to destination */
        vmovupd %ymm0, (%r14,%rcx,8)

        addq    $4, %rcx
        jmp     .Lk_vector

.Lk_scalar_loop:
        cmpq    %rsi, %rcx
        jge     .Lnext_j

        movsd   (%rax,%rcx,8), %xmm0        /* centre */
        movsd   (%rbx,%rcx,8), %xmm1        /* i-1 */
        movsd   (%rbp,%rcx,8), %xmm2        /* i+1 */
        movsd   (%r13,%rcx,8), %xmm3        /* j-1 */
        movsd   (%r10,%rcx,8), %xmm4        /* j+1 */
        movsd   -8(%rax,%rcx,8), %xmm5      /* k-1 */
        movsd   8(%rax,%rcx,8), %xmm6       /* k+1 */

        /* d_i */
        subsd   %xmm0, %xmm2
        subsd   %xmm0, %xmm1
        addsd   %xmm1, %xmm2

        /* d_j */
        subsd   %xmm0, %xmm4
        subsd   %xmm0, %xmm3
        addsd   %xmm3, %xmm4

        /* d_k */
        subsd   %xmm0, %xmm6
        subsd   %xmm0, %xmm5
        addsd   %xmm5, %xmm6

        /* sum */
        addsd   %xmm2, %xmm4
        addsd   %xmm6, %xmm4

        /* *0.125 */
        mulsd   %xmm15, %xmm4

        /* + centre */
        addsd   %xmm0, %xmm4

        /* store */
        movsd   %xmm4, (%r14,%rcx,8)

        incq    %rcx
        jmp     .Lk_scalar_loop

.Lnext_j:
        addq    $1, %r9
        movq    %r15, %rax
        imulq   %r12, %rax
        addq    %rdx, %rax
        /* recompute j-1, j+1 for new j */
        movq    %rax, %r13
        movq    %rsi, %r10
        shlq    $3, %r10
        subq    %r10, %r13
        leaq    (%rax,%r10), %r10
        jmp     .Lj_loop

.Lnext_i:
        addq    $1, %r12
        jmp     .Li_loop

.Lnext_half:
        /* swap source/destination */
        movq    %rdx, %r13
        movq    %rcx, %rdx
        movq    %r13, %rcx

        decq    %r8
        jmp     .Lhalfstep_loop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

.section .rodata
.align 32
.Lc125:
        .double 0.125
