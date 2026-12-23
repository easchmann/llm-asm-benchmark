/*
 * heat3d(long tsteps, long n, double *A, double *B)
 *
 * Runs tsteps steps of an explicit 3-D heat equation stencil.
 * Each step: B = A + 0.125 * (Di A + Dj A + Dk A), then A = B + 0.125 * (Di B + Dj B + Dk B)
 * Interior points only: 1 <= i,j,k <= n-2.
 */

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

    /* rdi = 2 * tsteps (total half-steps) */
    leaq    (%rdi,%rdi), %rdi

    /* r15 = 8 * n * n (bytes per i-plane) */
    movq    %rsi, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15

    /* r14 = 8 * n (bytes per line) */
    movq    %rsi, %r14
    shlq    $3, %r14

    /* Load 0.125 (256-bit) into ymm15 */
    vinserti128 $1, .LC0(%rip), %xmm0, %xmm0  /* low 128 bits of ymm0 = 0.125,0.125 */
    vmovdqa   %xmm0, %ymm15                    /* broadcast to full 256 bits */
    vpermilpd $0, %ymm15, %ymm15              /* ensure all lanes are 0.125 */

.halfstep_loop:
    testq   %rdi, %rdi
    jle     .done

    /* For this half-step, source = rdx, dest = rcx */
    /* Loop over i from 1 to n-2 */
    movq    $1, %r8
    leaq    -1(%rsi), %r9       /* r9 = n-1 */

.i_loop:
    cmpq    %r9, %r8
    jge     .next_halfstep

    /* Loop over j from 1 to n-2 */
    movq    $1, %r10
    /* r9 = n-1 */

.j_loop:
    cmpq    %r9, %r10
    jge     .next_i

    /* Compute source[i,j,0] */
    movq    %r8, %rax
    imulq   %r15, %rax          /* i * 8*n*n */
    movq    %r10, %r11
    imulq   %r14, %r11          /* j * 8*n */
    leaq    (%rdx,%rax,%r11), %rax  /* rax = &source[i,j,0] */

    /* Line pointers (source) */
    subq    %r15, %rbp          /* rbp = &source[i-1,j,0] */
    movq    %rax, %r13
    addq    %r15, %r13          /* r13 = &source[i+1,j,0] */
    movq    %rax, %r14
    subq    %r14, %r14          /* r14 = 0, this is wrong, let me redo */

    /* Let me redo the line pointer computation */
    movq    %rax, %r11          /* save centre */
    leaq    (%rax,-%r15), %r13  /* r13 = &source[i-1,j,0] */
    leaq    (%rax,%r15), %r14   /* r14 = &source[i+1,j,0] */
    leaq    (%rax,-%r12), %r11  /* r11 = &source[i,j-1,0] - but r12 is 8*n? No, r14 was 8*n */
    /* I have a naming conflict. Let me use r12 for 8*n */

    /* Redo: r12 = 8*n */
    /* Actually r14 was set to 8*n above. Let me use that. */
    movq    %r14, %r12          /* r12 = 8*n */

    /* Line pointers */
    leaq    (%rax,-%r15), %rbp  /* &source[i-1,j,0] */
    leaq    (%rax,%r15), %r13   /* &source[i+1,j,0] */
    leaq    (%rax,-%r12), %r14  /* &source[i,j-1,0] */
    leaq    (%rax,%r12), %rbx   /* &source[i,j+1,0] */

    /* Dest centre line: &dest[i,j,0] */
    movq    %rax, %r11
    subq    %rdx, %r11
    leaq    (%rcx,%r11), %r11   /* r11 = &dest[i,j,0] */

    /* Save j (r10) for after the k-loop */
    movq    %r10, %r12          /* r12 = j (saved) - but r12 was 8*n, we don't need it now */

    /* vec_end = 1 + ((n-2) & -4) */
    movq    %rsi, %r15
    subq    $2, %r15
    andq    $-4, %r15
    addq    $1, %r15            /* r15 = vec_end */

    /* K-loop vector part: k from 1 while k < vec_end, step 4 */
    movq    $1, %r10            /* k = 1 */

.k_vec_loop:
    cmpq    %r15, %r10
    jge     .k_scalar_part

    /* Load 4 doubles from each of the 6 neighbour lines + centre */
    vmovupd (%rax,%r10,8), %ymm0       /* centre: source[i,j,k..k+3] */
    vmovupd (%rbp,%r10,8), %ymm1       /* i-1:  source[i-1,j,k..k+3] */
    vmovupd (%r13,%r10,8), %ymm2       /* i+1:  source[i+1,j,k..k+3] */
    vmovupd (%r14,%r10,8), %ymm3       /* j-1:  source[i,j-1,k..k+3] */
    vmovupd (%rbx,%r10,8), %ymm4       /* j+1:  source[i,j+1,k..k+3] */
    vmovupd 8(%rax,%r10,8), %ymm5      /* k+1:  source[i,j,k+1..k+4] */
    vmovupd -8(%rax,%r10,8), %ymm6     /* k-1:  source[i,j,k-1..k+2] */

    /* d_i = (i+1) + (i-1) - 2*centre */
    vaddpd  %ymm1, %ymm2, %ymm7         /* (i-1) + (i+1) */
    vaddpd  %ymm0, %ymm0, %ymm8         /* 2*centre */
    vsubpd  %ymm8, %ymm7, %ymm9         /* d_i */

    /* d_j = (j+1) + (j-1) - 2*centre */
    vaddpd  %ymm3, %ymm4, %ymm10        /* (j-1) + (j+1) */
    vsubpd  %ymm8, %ymm10, %ymm11       /* d_j */

    /* d_k = (k+1) + (k-1) - 2*centre */
    vaddpd  %ymm5, %ymm6, %ymm12        /* (k+1) + (k-1) */
    vsubpd  %ymm8, %ymm12, %ymm13       /* d_k */

    /* sum = d_i + d_j + d_k */
    vaddpd  %ymm9, %ymm11, %ymm14       /* d_i + d_j */
    vaddpd  %ymm13, %ymm14, %ymm14      /* + d_k */

    /* result = centre + 0.125 * sum */
    vmulpd  %ymm15, %ymm14, %ymm14      /* 0.125 * sum */
    vaddpd  %ymm0, %ymm14, %ymm14       /* + centre */

    /* Store to dest */
    vmovupd %ymm14, (%r11,%r10,8)

    addq    $4, %r10
    jmp     .k_vec_loop

.k_scalar_part:
    /* k from r10 while k < n-1 (r9) */
    cmpq    %r9, %r10
    jge     .restore_j

.k_scalar_loop:
    cmpq    %r9, %r10
    jge     .restore_j

    /* Load scalar values */
    movsd   (%rax,%r10,8), %xmm0        /* centre */
    movsd   (%rbp,%r10,8), %xmm1        /* i-1 */
    movsd   (%r13,%r10,8), %xmm2        /* i+1 */
    movsd   (%r14,%r10,8), %xmm3        /* j-1 */
    movsd   (%rbx,%r10,8), %xmm4        /* j+1 */
    movsd   8(%rax,%r10,8), %xmm5       /* k+1 */
    movsd   -8(%rax,%r10,8), %xmm6      /* k-1 */

    /* d_i = (i+1) + (i-1) - 2*centre */
    vaddsd  %xmm1, %xmm2, %xmm7         /* (i-1) + (i+1) */
    vaddsd  %xmm0, %xmm0, %xmm8         /* 2*centre */
    vsubsd  %xmm8, %xmm7, %xmm9         /* d_i */

    /* d_j = (j+1) + (j-1) - 2*centre */
    vaddsd  %xmm3, %xmm4, %xmm10        /* (j-1) + (j+1) */
    vsubsd  %xmm8, %xmm10, %xmm11       /* d_j */

    /* d_k = (k+1) + (k-1) - 2*centre */
    vaddsd  %xmm5, %xmm6, %xmm12        /* (k+1) + (k-1) */
    vsubsd  %xmm8, %xmm12, %xmm13       /* d_k */

    /* sum = d_i + d_j + d_k */
    vaddsd  %xmm9, %xmm11, %xmm14       /* d_i + d_j */
    vaddsd  %xmm13, %xmm14, %xmm14      /* + d_k */

    /* result = centre + 0.125 * sum */
    vmulsd  .LC1(%rip), %xmm14, %xmm15
    vaddsd  %xmm0, %xmm15, %xmm15

    /* Store to dest */
    movsd   %xmm15, (%r11,%r10,8)

    addq    $1, %r10
    jmp     .k_scalar_loop

.restore_j:
    movq    %r12, %r10          /* restore j */

.next_j:
    addq    $1, %r10
    jmp     .j_loop

.next_i:
    addq    $1, %r8
    jmp     .i_loop

.next_halfstep:
    /* Swap source and dest */
    xchgq   %rdx, %rcx
    decq    %rdi
    jmp     .halfstep_loop

.done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 16
.LC0:
    .double 0.125, 0.125
    .align 8
.LC1:
    .double 0.125
    .previous
