.section .rodata
.align 32
const_0_125:
    .double 0.125, 0.125, 0.125, 0.125

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    /* Prologue: save callee-saved registers */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Load constant 0.125 into ymm15 */
    vmovapd const_0_125(%rip), %ymm15

    /* Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B */
    /* Half-steps = 2 * tsteps */
    shlq $1, %rdi               /* rdi = 2 * tsteps */

    /* Plane stride = 8 * n * n (bytes) */
    movq %rsi, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    movq %rax, %r15             /* r15 = plane_stride */

half_step_loop:
    /* rdx = source, rcx = dest */
    /* i loop: i from 1 to n-2 */
    movq $1, %r8                /* r8 = i */
i_loop:
    /* Check i < n-1 */
    movq %rsi, %rax
    decq %rax                   /* rax = n-1 */
    cmpq %rax, %r8
    jge end_i_loop

    /* j loop: j from 1 to n-2 */
    movq $1, %r9                /* r9 = j */
j_loop:
    /* Check j < n-1 */
    movq %rsi, %rax
    decq %rax                   /* rax = n-1 */
    cmpq %rax, %r9
    jge next_i

    /* Compute source line pointer rax = source + 8*((i*n + j)*n) */
    movq %r8, %rax
    imulq %rsi, %rax            /* i*n */
    addq %r9, %rax              /* i*n + j */
    imulq %rsi, %rax            /* (i*n + j)*n */
    shlq $3, %rax               /* *8 */
    addq %rdx, %rax             /* source + offset */

    /* Compute dest line pointer r14 = dest + same offset */
    movq %rax, %r14
    subq %rdx, %r14
    addq %rcx, %r14

    /* Neighbor line pointers */
    movq %rax, %rbx
    subq %r15, %rbx             /* rbx = i-1 line */
    movq %rax, %rbp
    addq %r15, %rbp             /* rbp = i+1 line */

    /* Compute 8*n in r11, then j+1 and j-1 lines */
    movq %rsi, %r11
    shlq $3, %r11               /* r11 = 8*n */
    leaq (%rax,%r11), %r13      /* r13 = j+1 line (rax + 8*n) */
    movq %rax, %r12
    subq %r11, %r12             /* r12 = j-1 line (rax - 8*n) */

    /* k_vec_end = 1 + ((n-2) & -4) */
    movq %rsi, %r11
    subq $2, %r11
    andq $-4, %r11
    incq %r11                   /* r11 = k_vec_end */

    /* k loop */
    movq $1, %r10               /* r10 = k */
vector_loop:
    cmpq %r11, %r10
    jge scalar_loop

    /* Vector body (4 doubles) */
    vmovupd (%rax,%r10,8), %ymm0                 /* c */
    vaddpd %ymm0, %ymm0, %ymm1                   /* 2c */
    vmovupd (%rbp,%r10,8), %ymm2                 /* i+1 */
    vsubpd %ymm1, %ymm2, %ymm2
    vaddpd (%rbx,%r10,8), %ymm2, %ymm2           /* d_i */
    vmovupd (%r13,%r10,8), %ymm3                 /* j+1 */
    vsubpd %ymm1, %ymm3, %ymm3
    vaddpd (%r12,%r10,8), %ymm3, %ymm3           /* d_j */
    vmovupd 8(%rax,%r10,8), %ymm4                /* k+1 */
    vsubpd %ymm1, %ymm4, %ymm4
    vaddpd -8(%rax,%r10,8), %ymm4, %ymm4         /* d_k */
    vmulpd %ymm15, %ymm2, %ymm2
    vmulpd %ymm15, %ymm3, %ymm3
    vmulpd %ymm15, %ymm4, %ymm4
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm4, %ymm2, %ymm2
    vaddpd %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%r10,8)

    addq $4, %r10
    jmp vector_loop

scalar_loop:
    /* r11 = n-1 for scalar bound */
    movq %rsi, %r11
    decq %r11
    cmpq %r11, %r10
    jge next_j

    /* Scalar body (1 double) */
    vmovsd (%rax,%r10,8), %xmm0                  /* c */
    vaddsd %xmm0, %xmm0, %xmm1                   /* 2c */
    vmovsd (%rbp,%r10,8), %xmm2                  /* i+1 */
    vsubsd %xmm1, %xmm2, %xmm2
    vaddsd (%rbx,%r10,8), %xmm2, %xmm2           /* d_i */
    vmovsd (%r13,%r10,8), %xmm3                  /* j+1 */
    vsubsd %xmm1, %xmm3, %xmm3
    vaddsd (%r12,%r10,8), %xmm3, %xmm3           /* d_j */
    vmovsd 8(%rax,%r10,8), %xmm4                 /* k+1 */
    vsubsd %xmm1, %xmm4, %xmm4
    vaddsd -8(%rax,%r10,8), %xmm4, %xmm4         /* d_k */
    vmulsd %xmm15, %xmm2, %xmm2
    vmulsd %xmm15, %xmm3, %xmm3
    vmulsd %xmm15, %xmm4, %xmm4
    vaddsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm4, %xmm2, %xmm2
    vaddsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%r14,%r10,8)

    incq %r10
    jmp scalar_loop

next_j:
    incq %r9
    jmp j_loop

next_i:
    incq %r8
    jmp i_loop

end_i_loop:
    /* Swap source and dest */
    xchgq %rdx, %rcx
    decq %rdi
    jnz half_step_loop

    /* Epilogue */
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size heat3d, .-heat3d
