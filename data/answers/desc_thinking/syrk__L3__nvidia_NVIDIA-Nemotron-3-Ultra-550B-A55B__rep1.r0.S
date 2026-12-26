/*
 * SYRK: Symmetric rank-k update
 * C := beta * C + alpha * A * A^T, lower triangle only.
 * 
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 * 
 * x86-64 assembly, GNU assembler (AT&T syntax), using AVX2.
 */

.section .text
.global syrk
.type syrk, @function
syrk:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers */
    movq    %rdi, %r12          /* n */
    movq    %rsi, %r13          /* m */
    /* xmm0 = alpha, xmm1 = beta */
    movq    %r8,  %r14          /* C */
    movq    %r9,  %r15          /* A */

    /* Broadcast alpha and beta to YMM registers for vector use */
    vbroadcastsd %xmm0, %ymm0   /* ymm0 = alpha */
    vbroadcastsd %xmm1, %ymm1   /* ymm1 = beta */

    /* Outer loop over i = 0 .. n-1 */
    xorq    %rbx, %rbx          /* i = 0 */
outer_loop:
    cmpq    %r12, %rbx
    jge     outer_done

    /* Compute base address of A[i] = A + i * m */
    movq    %rbx, %rax
    imulq   %r13, %rax
    addq    %r15, %rax          /* rax = A_i */

    /* Inner loop over j = 0 .. i */
    xorq    %rcx, %rcx          /* j = 0 */
inner_loop:
    cmpq    %rbx, %rcx
    jg      inner_done

    /* Compute base address of A[j] = A + j * m */
    movq    %rcx, %rdx
    imulq   %r13, %rdx
    addq    %r15, %rdx          /* rdx = A_j */

    /* Initialize four YMM accumulators to zero */
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    xorq    %r10, %r10          /* k = 0 */

    /* Vector loop processes 16 elements per iteration (4 YMM vectors) */
    movq    %r13, %r11
    subq    $15, %r11           /* r11 = m - 15 */
    jle     vector_cleanup

vector_loop:
    /* Load 4 vectors from A_i */
    vmovupd (%rax,%r10,8), %ymm6
    vmovupd 32(%rax,%r10,8), %ymm7
    vmovupd 64(%rax,%r10,8), %ymm8
    vmovupd 96(%rax,%r10,8), %ymm9
    /* Load 4 vectors from A_j */
    vmovupd (%rdx,%r10,8), %ymm10
    vmovupd 32(%rdx,%r10,8), %ymm11
    vmovupd 64(%rdx,%r10,8), %ymm12
    vmovupd 96(%rdx,%r10,8), %ymm13

    /* Multiply and accumulate (without FMA, using separate mul/add) */
    vmulpd  %ymm10, %ymm6, %ymm6
    vaddpd  %ymm6,  %ymm2, %ymm2
    vmulpd  %ymm11, %ymm7, %ymm7
    vaddpd  %ymm7,  %ymm3, %ymm3
    vmulpd  %ymm12, %ymm8, %ymm8
    vaddpd  %ymm8,  %ymm4, %ymm4
    vmulpd  %ymm13, %ymm9, %ymm9
    vaddpd  %ymm9,  %ymm5, %ymm5

    addq    $16, %r10
    cmpq    %r11, %r10
    jle     vector_loop

vector_cleanup:
    /* Horizontal sum of the four YMM accumulators into xmm2 */
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm6
    vaddpd  %xmm6, %xmm3, %xmm3
    vextractf128 $1, %ymm4, %xmm6
    vaddpd  %xmm6, %xmm4, %xmm4
    vextractf128 $1, %ymm5, %xmm6
    vaddpd  %xmm6, %xmm5, %xmm5

    vaddpd  %xmm3, %xmm2, %xmm2
    vaddpd  %xmm5, %xmm4, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2   /* xmm2[0] = total sum from vector part */

    /* Scalar cleanup for remaining k */
    movq    %r13, %r11            /* m */
scalar_loop:
    cmpq    %r11, %r10
    jge     dot_done
    vmovsd  (%rax,%r10,8), %xmm3
    vmovsd  (%rdx,%r10,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %r10
    jmp     scalar_loop

dot_done:
    /* Multiply dot product by alpha */
    vmulsd  %xmm0, %xmm2, %xmm2   /* xmm0 holds alpha */

    /* Compute address of C[i][j] = C + i*n + j */
    movq    %rbx, %r11
    imulq   %r12, %r11
    addq    %rcx, %r11
    addq    %r14, %r11            /* r11 = &C[i][j] */

    /* C[i][j] = beta * C[i][j] + alpha * dot */
    vmovsd  (%r11), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3   /* xmm1 holds beta */
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11)

    /* Next j */
    incq    %rcx
    jmp     inner_loop

inner_done:
    /* Next i */
    incq    %rbx
    jmp     outer_loop

outer_done:
    vzeroupper

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
