.globl syrk
.type syrk, @function
syrk:
    /* Save callee-saved registers */
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Arguments:
       rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A */
    mov     %rdi, %rbp          /* n */
    mov     %rsi, %rbx          /* m */
    mov     %rdx, %r12          /* C base */
    mov     %rcx, %r13          /* A base */
    /* alpha in xmm0, beta in xmm1 */

    /* Outer loop over i = 0..n-1 */
    xor     %r14, %r14          /* i = 0 */
.loop_i:
    cmp     %r14, %rbp
    jge     .end_i

    /* Compute base pointers for row i of C and A */
    mov     %r14, %rax
    imul    %rbp, %rax          /* i * n */
    lea     (%r12,%rax,8), %r8  /* C + i*n*8 -> C_row_i */

    mov     %r14, %rax
    imul    %rbx, %rax          /* i * m */
    lea     (%r13,%rax,8), %r9  /* A + i*m*8 -> A_row_i */

    /* Loop over j = 0..i in blocks of 4 */
    xor     %r15, %r15          /* j = 0 */
.loop_j_block:
    cmp     %r15, %r14
    jg      .end_j_block        /* j > i -> done with this i */

    /* Determine block size (1..4) */
    mov     %r14, %rax
    sub     %r15, %rax
    inc     %rax                /* rax = i - j + 1 */
    cmp     $4, %rax
    jge     .block_full
    mov     %rax, %r10          /* block count = rax (1..3) */
    jmp     .block_setup
.block_full:
    mov     $4, %r10            /* block count = 4 */
.block_setup:

    /* Zero vector accumulators for up to 4 j's */
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7

    /* Compute base pointers for the j rows of A */
    mov     %r15, %rax
    imul    %rbx, %rax          /* j * m */
    lea     (%r13,%rax,8), %rdx /* A_row_j0 */
    lea     (%rdx,%rbx,8), %rcx /* A_row_j1 = A_row_j0 + m*8 */
    lea     (%rcx,%rbx,8), %rsi /* A_row_j2 */
    lea     (%rsi,%rbx,8), %rdi /* A_row_j3 */

    /* Vectorized loop over k (step 4) */
    xor     %rax, %rax          /* k = 0 */
    cmp     $4, %rbx
    jl      .after_vector_loop  /* if m < 4, skip vector loop */

    mov     %rbx, %r11
    sub     $4, %r11            /* r11 = m - 4 */
.vector_loop:
    /* Load 4 elements from A[i] */
    vmovupd (%r9,%rax,8), %ymm0

    /* j0 */
    vmovupd (%rdx,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    cmp     $1, %r10
    jle     .vec_next1

    /* j1 */
    vmovupd (%rcx,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm5, %ymm5
.vec_next1:
    cmp     $2, %r10
    jle     .vec_next2

    /* j2 */
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm6, %ymm6
.vec_next2:
    cmp     $3, %r10
    jle     .vec_next3

    /* j3 */
    vmovupd (%rdi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm7, %ymm7
.vec_next3:

    add     $4, %rax
    cmp     %r11, %rax
    jle     .vector_loop

.after_vector_loop:
    /* Horizontal sum of vector accumulators -> scalar xmm4..xmm7 */
    vextractf128 $1, %ymm4, %xmm8
    vaddpd  %xmm8, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    cmp     $1, %r10
    jle     .scalar_loop_start

    vextractf128 $1, %ymm5, %xmm8
    vaddpd  %xmm8, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    cmp     $2, %r10
    jle     .scalar_loop_start

    vextractf128 $1, %ymm6, %xmm8
    vaddpd  %xmm8, %xmm6, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6
    cmp     $3, %r10
    jle     .scalar_loop_start

    vextractf128 $1, %ymm7, %xmm8
    vaddpd  %xmm8, %xmm7, %xmm7
    vhaddpd %xmm7, %xmm7, %xmm7

.scalar_loop_start:
    /* Scalar remainder loop for k = rax .. m-1 */
    cmp     %rbx, %rax
    jge     .scalar_loop_done
.scalar_loop:
    vmovsd  (%r9,%rax,8), %xmm9          /* A[i][k] */

    /* j0 */
    vmovsd  (%rdx,%rax,8), %xmm10
    vmulsd  %xmm9, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm4, %xmm4
    cmp     $1, %r10
    jle     .scalar_next

    /* j1 */
    vmovsd  (%rcx,%rax,8), %xmm10
    vmulsd  %xmm9, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm5, %xmm5
    cmp     $2, %r10
    jle     .scalar_next

    /* j2 */
    vmovsd  (%rsi,%rax,8), %xmm10
    vmulsd  %xmm9, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm6, %xmm6
    cmp     $3, %r10
    jle     .scalar_next

    /* j3 */
    vmovsd  (%rdi,%rax,8), %xmm10
    vmulsd  %xmm9, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm7, %xmm7
.scalar_next:
    inc     %rax
    cmp     %rbx, %rax
    jl      .scalar_loop

.scalar_loop_done:
    /* Update C[i][j] = beta*C[i][j] + alpha*dot */
    mov     %r15, %rax
    lea     (%r8,%rax,8), %r11           /* &C[i][j0] */

    /* j0 */
    vmovsd  (%r11), %xmm9
    vmulsd  %xmm1, %xmm9, %xmm9          /* beta * C */
    vmulsd  %xmm0, %xmm4, %xmm10         /* alpha * dot */
    vaddsd  %xmm10, %xmm9, %xmm9
    vmovsd  %xmm9, (%r11)
    cmp     $1, %r10
    jle     .block_done

    /* j1 */
    vmovsd  8(%r11), %xmm9
    vmulsd  %xmm1, %xmm9, %xmm9
    vmulsd  %xmm0, %xmm5, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmovsd  %xmm9, 8(%r11)
    cmp     $2, %r10
    jle     .block_done

    /* j2 */
    vmovsd  16(%r11), %xmm9
    vmulsd  %xmm1, %xmm9, %xmm9
    vmulsd  %xmm0, %xmm6, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmovsd  %xmm9, 16(%r11)
    cmp     $3, %r10
    jle     .block_done

    /* j3 */
    vmovsd  24(%r11), %xmm9
    vmulsd  %xmm1, %xmm9, %xmm9
    vmulsd  %xmm0, %xmm7, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmovsd  %xmm9, 24(%r11)

.block_done:
    add     %r10, %r15                   /* j += block_count */
    jmp     .loop_j_block

.end_j_block:
    inc     %r14
    jmp     .loop_i

.end_i:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
.size syrk, .-syrk
