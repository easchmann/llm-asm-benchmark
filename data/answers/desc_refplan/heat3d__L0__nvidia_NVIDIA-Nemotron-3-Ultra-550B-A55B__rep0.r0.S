.section .rodata
.align 32
c_0_125:
    .double 0.125, 0.125, 0.125, 0.125

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            /* space for vector limit */

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    /* r15 = 8 * n * n (bytes per i-plane) */
    movq    %rsi, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15

    /* half-step counter = 2 * tsteps */
    shlq    $1, %rdi

    /* load constant 0.125 into ymm15 and xmm15 */
    vmovupd c_0_125(%rip), %ymm15
    vmovsd  c_0_125(%rip), %xmm15

    /* precompute vector limit = 1 + ((n-2) & -4) and store on stack */
    movq    %rsi, %rax
    subq    $2, %rax
    andq    $-4, %rax
    addq    $1, %rax
    movq    %rax, (%rsp)        /* save vector limit */

half_step_loop:
    /* i loop: i from 1 to n-2 */
    movq    $1, %r8             /* i = 1 */
i_loop:
    leaq    -1(%rsi), %rax      /* n-1 */
    cmpq    %rax, %r8
    jge     i_loop_end

    /* j loop: j from 1 to n-2 */
    movq    $1, %r9             /* j = 1 */
j_loop:
    leaq    -1(%rsi), %rax      /* n-1 */
    cmpq    %rax, %r9
    jge     j_loop_end

    /* load vector limit into r11 */
    movq    (%rsp), %r11

    /* compute source line base: rax = rdx + 8*((i*n + j)*n) = rdx + i*r15 + j*8*n */
    movq    %r8, %rax
    imulq   %r15, %rax          /* i * 8*n*n */
    leaq    (%rsi,%rsi,8), %rbp /* 8*n in rbp temporarily */
    movq    %r9, %rbx
    imulq   %rbp, %rbx          /* j * 8*n */
    addq    %rbx, %rax
    addq    %rdx, %rax          /* rax = source line base (k=0) */

    /* dest line base: r14 = rcx + same offset */
    movq    %r8, %r14
    imulq   %r15, %r14
    addq    %rbx, %r14
    addq    %rcx, %r14          /* r14 = dest line base */

    /* i-1 line base: rbx = rax - r15 */
    movq    %rax, %rbx
    subq    %r15, %rbx

    /* i+1 line base: rbp = rax + r15 */
    movq    %rax, %rbp
    addq    %r15, %rbp

    /* j-1 line base: r12 = rax - 8*n */
    movq    %rax, %r12
    subq    %rbp, %r12          /* rbp holds 8*n here */

    /* j+1 line base: r13 = rax + 8*n */
    movq    %rax, %r13
    addq    %rbp, %r13

    /* rbp now free, restore 8*n in rbp? Not needed, we have r12/r13. */

    /* Vector part: k from 1 to r11-1, step 4 */
    movq    $1, %r10            /* k = 1 */
k_vector_loop:
    cmpq    %r11, %r10
    jge     k_vector_end

    vmovupd (%rax,%r10,8), %ymm0        /* center */
    vmovupd (%rbp,%r10,8), %ymm1        /* i+1 */
    vmovupd (%rbx,%r10,8), %ymm2        /* i-1 */
    vmovupd (%r13,%r10,8), %ymm3        /* j+1 */
    vmovupd (%r12,%r10,8), %ymm4        /* j-1 */
    vmovupd 32(%rax,%r10,8), %ymm5      /* k+1 */
    vmovupd -32(%rax,%r10,8), %ymm6     /* k-1 */

    vaddpd  %ymm0, %ymm0, %ymm7         /* 2*center */
    vsubpd  %ymm7, %ymm1, %ymm1         /* i+1 - 2*center */
    vaddpd  %ymm2, %ymm1, %ymm1         /* + i-1 -> d_i */
    vsubpd  %ymm7, %ymm3, %ymm3         /* j+1 - 2*center */
    vaddpd  %ymm4, %ymm3, %ymm3         /* + j-1 -> d_j */
    vsubpd  %ymm7, %ymm5, %ymm5         /* k+1 - 2*center */
    vaddpd  %ymm6, %ymm5, %ymm5         /* + k-1 -> d_k */

    vmulpd  %ymm15, %ymm1, %ymm1        /* 0.125*d_i */
    vmulpd  %ymm15, %ymm3, %ymm3        /* 0.125*d_j */
    vmulpd  %ymm15, %ymm5, %ymm5        /* 0.125*d_k */

    vaddpd  %ymm3, %ymm1, %ymm1         /* 0.125*d_i + 0.125*d_j */
    vaddpd  %ymm5, %ymm1, %ymm1         /* + 0.125*d_k */
    vaddpd  %ymm0, %ymm1, %ymm1         /* + center */

    vmovupd %ymm1, (%r14,%r10,8)        /* store */

    addq    $4, %r10
    jmp     k_vector_loop
k_vector_end:

    /* Scalar part: k from r11 to n-2 */
    /* load n-1 into r11 (overwrite vector limit) */
    leaq    -1(%rsi), %r11
k_scalar_loop:
    cmpq    %r11, %r10
    jge     k_scalar_end

    vmovsd  (%rax,%r10,8), %xmm0        /* center */
    vmovsd  (%rbp,%r10,8), %xmm1        /* i+1 */
    vmovsd  (%rbx,%r10,8), %xmm2        /* i-1 */
    vmovsd  (%r13,%r10,8), %xmm3        /* j+1 */
    vmovsd  (%r12,%r10,8), %xmm4        /* j-1 */
    vmovsd  8(%rax,%r10,8), %xmm5       /* k+1 */
    vmovsd  -8(%rax,%r10,8), %xmm6      /* k-1 */

    vaddsd  %xmm0, %xmm0, %xmm7         /* 2*center */
    vsubsd  %xmm7, %xmm1, %xmm1         /* i+1 - 2*center */
    vaddsd  %xmm2, %xmm1, %xmm1         /* + i-1 -> d_i */
    vsubsd  %xmm7, %xmm3, %xmm3         /* j+1 - 2*center */
    vaddsd  %xmm4, %xmm3, %xmm3         /* + j-1 -> d_j */
    vsubsd  %xmm7, %xmm5, %xmm5         /* k+1 - 2*center */
    vaddsd  %xmm6, %xmm5, %xmm5         /* + k-1 -> d_k */

    vmulsd  %xmm15, %xmm1, %xmm1        /* 0.125*d_i */
    vmulsd  %xmm15, %xmm3, %xmm3        /* 0.125*d_j */
    vmulsd  %xmm15, %xmm5, %xmm5        /* 0.125*d_k */

    vaddsd  %xmm3, %xmm1, %xmm1         /* 0.125*d_i + 0.125*d_j */
    vaddsd  %xmm5, %xmm1, %xmm1         /* + 0.125*d_k */
    vaddsd  %xmm0, %xmm1, %xmm1         /* + center */

    vmovsd  %xmm1, (%r14,%r10,8)        /* store */

    incq    %r10
    jmp     k_scalar_loop
k_scalar_end:

    /* next j */
    incq    %r9
    jmp     j_loop
j_loop_end:

    /* next i */
    incq    %r8
    jmp     i_loop
i_loop_end:

    /* swap source and destination (rdx <-> rcx) */
    movq    %rdx, %rax
    movq    %rcx, %rdx
    movq    %rax, %rcx

    /* next half-step */
    decq    %rdi
    jnz     half_step_loop

    /* cleanup */
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
.size heat3d, .-heat3d
