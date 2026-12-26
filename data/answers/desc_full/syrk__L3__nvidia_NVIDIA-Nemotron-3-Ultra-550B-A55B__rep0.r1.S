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

    /* Broadcast alpha and beta to vector registers */
    vbroadcastsd %xmm0, %ymm0   /* alpha vector */
    vbroadcastsd %xmm1, %ymm1   /* beta vector */

    /* Outer loop over i = 0..n-1 */
    xor     %r14, %r14          /* i = 0 */
.loop_i:
    cmp     %r14, %rbp
    jge     .end_i

    /* Base pointers for row i of C and A */
    mov     %r14, %rax
    imul    %rbp, %rax          /* i * n */
    lea     (%r12,%rax,8), %r8  /* C + i*n*8 -> C_row_i */

    mov     %r14, %rax
    imul    %rbx, %rax          /* i * m */
    lea     (%r13,%rax,8), %r9  /* A + i*m*8 -> A_row_i */

    /* Loop over j = 0..i */
    xor     %r15, %r15          /* j = 0 */
.loop_j:
    cmp     %r15, %r14
    jg      .end_j              /* j > i -> done with this i */

    /* Base pointer for row j of A */
    mov     %r15, %rax
    imul    %rbx, %rax          /* j * m */
    lea     (%r13,%rax,8), %r10 /* A_row_j */

    /* Address of C[i][j] */
    lea     (%r8,%r15,8), %r11  /* &C[i][j] */

    /* Compute dot product of A_row_i and A_row_j */
    vxorpd  %ymm4, %ymm4, %ymm4 /* accumulator */

    /* Vectorized loop over k (step 4) */
    xor     %rax, %rax          /* k = 0 */
    cmp     $4, %rbx
    jl      .scalar_loop        /* if m < 4, skip vector loop */

    mov     %rbx, %rcx
    and     $-4, %rcx           /* rcx = m rounded down to multiple of 4 */
.vector_loop:
    vmovupd (%r9,%rax,8), %ymm2     /* A[i][k:k+3] */
    vmovupd (%r10,%rax,8), %ymm3    /* A[j][k:k+3] */
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    add     $4, %rax
    cmp     %rcx, %rax
    jl      .vector_loop

    /* Horizontal sum of ymm4 */
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    /* Low 64 bits of xmm4 now contain the sum */

.scalar_loop:
    cmp     %rbx, %rax
    jge     .dot_done
    vmovsd  (%r9,%rax,8), %xmm5     /* A[i][k] */
    vmovsd  (%r10,%rax,8), %xmm6    /* A[j][k] */
    vmulsd  %xmm5, %xmm6, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    inc     %rax
    jmp     .scalar_loop

.dot_done:
    /* C[i][j] = beta * C[i][j] + alpha * dot */
    vmovsd  (%r11), %xmm5           /* C[i][j] */
    vmulsd  %xmm1, %xmm5, %xmm5     /* beta * C */
    vmulsd  %xmm0, %xmm4, %xmm6     /* alpha * dot */
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%r11)

    inc     %r15
    jmp     .loop_j

.end_j:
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
