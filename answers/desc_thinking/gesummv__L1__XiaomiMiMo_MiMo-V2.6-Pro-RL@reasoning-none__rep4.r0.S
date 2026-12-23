/*
 * n:      rdi
 * alpha:  xmm0 (scalar double)
 * beta:   xmm1 (scalar double)
 * A:      rsi
 * B:      rdx
 * tmp:    rcx
 * x:      r8
 * y:      r9
 */
    .globl gesummv
    .type gesummv, @function
gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    
    /* Allocate stack space */
    subq    $256, %rsp

    /* Store scalar parameters */
    movsd   %xmm0, -8(%rbp)
    movsd   %xmm1, -16(%rbp)
    
    /* Store arguments */
    movq    %rdi, -24(%rbp)    /* n */
    movq    %rsi, -32(%rbp)    /* A */
    movq    %rdx, -40(%rbp)    /* B */
    movq    %rcx, -48(%rbp)    /* tmp */
    movq    %r8,  -56(%rbp)    /* x */
    movq    %r9,  -64(%rbp)    /* y */

    /* Load n into r10 */
    movq    %rdi, %r10
    
    /* Check if n == 0 */
    testq   %r10, %r10
    jle     .loop_i_end

    /* Calculate x_len = n * 8, store in r11 */
    movq    %r10, %rax
    salq    $3, %rax
    movq    %rax, %r11
    
    /* Vector length (in elements) */
    movq    $4, %rax
    
.loop_i:
    /* Check if n >= 4 */
    cmpq    %rax, %r10
    jge     .process_vector
    
    /* Tail processing with scalar ops */
    movq    %r10, %r11
    cmpq    $0, %r11
    je      .loop_i_end
    
.loop_k_blas:
    /* Calculate row offsets */
    /* i = r12 */
    movq    %r12, %rax
    salq    $3, %rax          /* i * 8 (byte offset for x, tmp, y) */
    
    /* A row offset: i * x_len */
    movq    %r12, %rbx
    imulq   -80(%rbp), %rbx   /* rbx = i * x_len */
    
    /* B row offset: i * x_len */
    movq    %r12, %rcx
    imulq   -80(%rbp), %rcx   /* rcx = i * x_len */
    
    /* Accumulators */
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1

    /* Inner loop over j (r13) */
    movq    $0, %r13
.loop_j_blas:
    cmpq    %r13, %r10
    jbe     .sum_j_end_blas
    
    /* Load A[i][j] */
    movq    -32(%rbp), %rdx
    addq    %rbx, %rdx
    movq    %r13, %rsi
    salq    $3, %rsi
    addq    %rsi, %rdx
    movsd   (%rdx), %xmm2
    
    /* Load B[i][j] */
    movq    -40(%rbp), %rdx
    addq    %rcx, %rdx
    addq    %rsi, %rdx
    movsd   (%rdx), %xmm3
    
    /* Load x[j] */
    movq    -56(%rbp), %rdx
    addq    %rsi, %rdx
    movsd   (%rdx), %xmm4
    
    /* Multiply and add */
    mulsd   %xmm4, %xmm2
    addsd   %xmm2, %xmm0
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm1
    
    addq    $1, %r13
    jmp     .loop_j_blas

.sum_j_end_blas:
    /* tmp[i] = sum A * x */
    movq    -48(%rbp), %rdx
    addq    %rax, %rdx
    movsd   %xmm0, (%rdx)
    
    /* y[i] = sum B * x */
    movq    -64(%rbp), %rdx
    addq    %rax, %rdx
    movsd   %xmm1, (%rdx)
    
    /* y[i] = alpha * tmp[i] + beta * y[i] */
    mulsd   -8(%rbp), %xmm0
    mulsd   -16(%rbp), %xmm1
    addsd   %xmm0, %xmm1
    
    movq    -64(%rbp), %rdx
    addq    %rax, %rdx
    movsd   %xmm1, (%rdx)
    
    addq    $1, %r12
    subq    $1, %r11
    jnz     .loop_k_blas
    
    jmp     .loop_i_end

.process_vector:
    /* Allocate row offsets */
    movq    %r12, %rax
    salq    $5, %rax           /* i * 32 bytes */
    movq    %rax, -72(%rbp)    /* A row offset */
    movq    %rax, -80(%rbp)    /* B row offset */
    
    /* Initialize vector accumulators */
    vmovapd %ymm0, %ymm1
    vmovapd %ymm0, %ymm2
    vmovapd %ymm0, %ymm3
    vmovapd %ymm0, %ymm4
    
    /* rdi = j index */
    xorq    %rdi, %rdi
.loop_j_vec:
    cmpq    %rdi, %r10
    je      .sum_j_end_vec
    
    /* Load x[j..j+3] */
    vmovupd (%r8, %rdi, 8), %ymm5
    
    /* Load A[i][j..] */
    vmovupd (%rsi, %r13, 8), %ymm6
    
    /* Load B[i][j..] */
    vmovupd (%rdx, %r14, 8), %ymm7
    
    /* vA * x */
    vmulpd  %ymm5, %ymm6, %ymm6
    vaddpd  %ymm1, %ymm6, %ymm1
    
    /* vB * x */
    vmulpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm2, %ymm7, %ymm2
    
    addq    $4, %rdi
    addq    $4, %r13
    addq    $4, %r14
    jmp     .loop_j_vec
    # comment: end of loop_j_vec

.sum_j_end_vec:
    /* Horizontal reduction on ymm1 and ymm2 */
    vextractf128 $1, %ymm1, %xmm8
    addpd   %xmm8, %xmm1
    haddpd  %xmm1, %xmm1
    
    vextractf128 $1, %ymm2, %xmm9
    addpd   %xmm9, %xmm2
    haddpd  %xmm2, %xmm2
    
    /* Store tmp[i] */
    movq    -88(%rbp), %rax
    movsd   %xmm1, (%rax)
    
    /* Store y[i] before scaling */
    movq    -64(%rbp), %rax
    addq    %r12, %rax
    movsd   %xmm2, (%rax)
    
    /* y[i] = alpha * tmp[i] + beta * y[i] */
    mulsd   -8(%rbp), %xmm1
    mulsd   -16(%rbp), %xmm2
    addsd   %xmm1, %xmm2
    
    movsd   %xmm2, (%rax)
    
    addq    $4, %r12
    subq    $4, %r10
    jmp     .loop_i

.loop_i_end:
    addq    $256, %rsp
    popq    %rbp
    ret
