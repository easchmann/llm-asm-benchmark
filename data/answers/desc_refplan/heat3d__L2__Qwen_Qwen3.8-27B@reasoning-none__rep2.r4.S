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

    /* r14 = 8 * n (bytes per j-line) */
    movq    %rsi, %r14
    shlq    $3, %r14

    /* r9 = n - 1 (upper bound for interior loops: loop while index < n-1) */
    leaq    -1(%rsi), %r9

    /* Load 0.125 (256-bit) into ymm15 */
    vmovsd  .LC1(%rip), %xmm15
    vinserti128 $1, %xmm15, %ymm15, %ymm15

.halfstep_loop:
    testq   %rdi, %rdi
    jle     .done

    /* rdi is the half-step counter; source = rdx, dest = rcx */

    /* i from 1 to n-2 */
    movq    $1, %r8

.i_loop:
    cmpq    %r9, %r8
    jge     .next_halfstep

    /* j from 1 to n-2 */
    movq    $1, %r10

.j_loop:
    cmpq    %r9, %r10
    jge     .next_i

    /* Compute offset for source[i,j,0] and dest[i,j,0] */
    /* offset = (i*n + j) * n * 8 = i*n^2*8 + j*n*8 */
    movq    %r8, %rax
    imulq   %r15, %rax              /* i * 8*n*n */
    movq    %r10, %r11
    imulq   %r14, %r11              /* j * 8*n */
    addq    %r11, %rax              /* rax = offset */
    leaq    (%rdx,%rax), %rax       /* rax = &src[i,j,0] */
    leaq    (%rcx,%rax), %r12       /* r12 = &dst[i,j,0]  (same offset) */

    /* Neighbour line pointers in source */
    leaq    (%rax,%r15), %rbx       /* rbx = &src[i+1,j,0] */
    movq    %rax, %r13
    subq    %r15, %r13              /* r13 = &src[i-1,j,0] */
    leaq    (%rax,%r14), %rbp       /* rbp = &src[i,j+1,0] */
    movq    %rax, %r11
    subq    %r14, %r11              /* r11 = &src[i,j-1,0] */

    /* Vector end for k: 1 + ((n-2) & -4), but not exceeding n-1 */
    /* We process k = 1, 2, ... while k+3 < n-1, i.e., k < n-4 */
    /* Vector k-loop: k from 1 while k < n-4, step 4 */
    /* Compute vec_end: largest k such that k+3 <= n-2, i.e., k <= n-5 */
    /* So we need k < n-4 for the vector loop to handle 4 elements k, k+1, k+2, k+3 all < n-1 */
    movq    %rsi, %r14
    subq    $4, %r14                /* vec_end = n-4, loop while k < n-4 */

    /* Vector k-loop: k from 1 while k < r14 (which is n-4), step 4 */
    /* But we also need k >= 1 and k+3 <= n-2, which is k <= n-5, so k < n-4 */
    /* Also need to check that vec_end > 1 to enter the loop */
    movq    $1, %r10

.k_vec_loop:
    cmpq    %r14, %r10
    jge     .k_scalar_start

    /* Load 4 doubles from centre and neighbours */
    vmovupd (%rax,%r10,8), %ymm0        /* centre: src[i,j,k..k+3] */
    vmovupd (%rbx,%r10,8), %ymm1        /* i+1 */
    vmovupd (%r13,%r10,8), %ymm2        /* i-1 */
    vmovupd (%rbp,%r10,8), %ymm3        /* j+1 */
    vmovupd (%r11,%r10,8), %ymm4        /* j-1 */
    vmovupd 8(%rax,%r10,8), %ymm5       /* k+1 */
    vmovupd -8(%rax,%r10,8), %ymm6      /* k-1 */

    /* d_i = (i+1) + (i-1) - 2*centre */
    vaddpd  %ymm1, %ymm2, %ymm7         /* (i+1)+(i-1) */
    vaddpd  %ymm0, %ymm0, %ymm8         /* 2*centre */
    vsubpd  %ymm8, %ymm7, %ymm9         /* d_i */

    /* d_j = (j+1) + (j-1) - 2*centre */
    vaddpd  %ymm3, %ymm4, %ymm10        /* (j+1)+(j-1) */
    vsubpd  %ymm8, %ymm10, %ymm11       /* d_j */

    /* d_k = (k+1) + (k-1) - 2*centre */
    vaddpd  %ymm5, %ymm6, %ymm12        /* (k+1)+(k-1) */
    vsubpd  %ymm8, %ymm12, %ymm13       /* d_k */

    /* sum = d_i + d_j + d_k */
    vaddpd  %ymm9, %ymm11, %ymm14       /* d_i + d_j */
    vaddpd  %ymm13, %ymm14, %ymm14      /* + d_k */

    /* result = centre + 0.125 * sum */
    vmulpd  %ymm15, %ymm14, %ymm14
    vaddpd  %ymm0, %ymm14, %ymm14

    /* Store to dest */
    vmovupd %ymm14, (%r12,%r10,8)

    addq    $4, %r10
    jmp     .k_vec_loop

.k_scalar_start:
    /* Scalar k-loop: k from r10 while k < n-1 (r9) */
    /* r10 currently holds the next k after vector part, or 1 if vector was skipped */
    /* But if vector didn't run, r10 is 1. If vector ran, r10 >= vec_end. */
    /* We need to make sure r10 is at least 1 and we process all remaining k. */
    /* Actually, if n <= 4, vec_end <= 1, so vector loop doesn't run and r10 = 1. */
    /* If n = 5, vec_end = 1, vector loop doesn't run, r10 = 1. */
    /* If n = 6, vec_end = 2, k=1: 1<2 so vector runs for k=1, then r10=5. 
       Scalar: k=5,6? No, k < n-1 = 5, so k=5 is not < 5. So scalar starts at 5 but 5<5 is false.
       But we need to process k=5? No, interior is k=1 to 4 for n=6.
       Vector processed k=1,2,3,4. Scalar should start at 5, but 5 < 5 is false. Good. */
    /* If n = 7, vec_end = 3, k=1: 1<3, process k=1..4, r10=5. k=5: 5<3 false. 
       Scalar: k=5, k<6. Process k=5. k=6: 6<6 false. But interior is k=1..5 for n=7.
       Vector processed 1,2,3,4. Scalar needs to process 5. Good. */

    .k_scalar_loop:
    cmpq    %r9, %r10
    jge     .next_j

    movsd   (%rax,%r10,8), %xmm0         /* centre */
    movsd   (%rbx,%r10,8), %xmm1         /* i+1 */
    movsd   (%r13,%r10,8), %xmm2         /* i-1 */
    movsd   (%rbp,%r10,8), %xmm3         /* j+1 */
    movsd   (%r11,%r10,8), %xmm4         /* j-1 */
    movsd   8(%rax,%r10,8), %xmm5        /* k+1 */
    movsd   -8(%rax,%r10,8), %xmm6       /* k-1 */

    vaddsd  %xmm1, %xmm2, %xmm7          /* (i+1)+(i-1) */
    vaddsd  %xmm0, %xmm0, %xmm8          /* 2*centre */
    vsubsd  %xmm8, %xmm7, %xmm9          /* d_i */
    vaddsd  %xmm3, %xmm4, %xmm10         /* (j+1)+(j-1) */
    vsubsd  %xmm8, %xmm10, %xmm11        /* d_j */
    vaddsd  %xmm5, %xmm6, %xmm12         /* (k+1)+(k-1) */
    vsubsd  %xmm8, %xmm12, %xmm13        /* d_k */
    vaddsd  %xmm9, %xmm11, %xmm14        /* d_i + d_j */
    vaddsd  %xmm13, %xmm14, %xmm14       /* + d_k */
    vmulsd  .LC1(%rip), %xmm14, %xmm15   /* 0.125 * sum */
    vaddsd  %xmm0, %xmm15, %xmm15        /* + centre */
    movsd   %xmm15, (%r12,%r10,8)

    addq    $1, %r10
    jmp     .k_scalar_loop

.next_j:
    addq    $1, %r10
    jmp     .j_loop

.next_i:
    addq    $1, %r8
    jmp     .i_loop

.next_halfstep:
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
    .align 8
.LC1:
    .double 0.125
    .previous
