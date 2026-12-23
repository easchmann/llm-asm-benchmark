.globl trmm
.type trmm, @function
trmm:
    /* Prologue: save callee-saved registers */
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Move arguments to working registers */
    mov     %rdi, %r11        /* m */
    mov     %rsi, %r10        /* n */
    /* alpha is in %xmm0 */
    /* A is in %rdx */
    /* B is in %rcx */

    /* Broadcast alpha to all lanes of %ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* Compute constants */
    mov     %r10, %r13
    shl     $3, %r13          /* r13 = n * 8 (n_bytes) */

    mov     %r11, %r14
    shl     $3, %r14          /* r14 = m * 8 (m_bytes) */

    mov     %r10, %r15
    add     $3, %r15
    shr     $2, %r15          /* r15 = n_chunks = (n + 3) / 4 */

    /* Initialize outer loop index i = 0 */
    xor     %r8, %r8          /* i = 0 */
    xor     %rax, %rax        /* base_i_bytes = i * n_bytes = 0 */

.loop_i:
    cmp     %r11, %r8
    jge     .end_i

    /* Initialize j_chunk = 0 */
    xor     %rsi, %rsi

.loop_j_chunk:
    cmp     %r15, %rsi
    jge     .end_j_chunk

    /* Initialize inner loop over k */
    mov     %r8, %r9
    inc     %r9               /* k = i + 1 */

    mov     %rax, %rdi
    add     %r13, %rdi        /* base_k_bytes = (i+1) * n_bytes */

    /* Compute A_ptr = A + (i+1)*m_bytes + i*8 */
    imul    %r14, %r8, %r12   /* r12 = i * m_bytes */
    lea     (%rdx,%r12,%r14,%r8,8), %r12  /* A + i*m_bytes + m_bytes + i*8 */

    /* Load B[i, j_chunk] into accumulator %ymm1 */
    vmovupd (%rcx,%rax,%rsi,32), %ymm1

.loop_k:
    cmp     %r11, %r9
    jge     .end_k

    /* Load A[k,i] (scalar) and broadcast to %ymm2 */
    vmovsd  (%r12), %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* Load B[k, j_chunk] into %ymm3 */
    vmovupd (%rcx,%rdi,%rsi,32), %ymm3

    /* Multiply-add: ymm1 += ymm2 * ymm3 */
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    /* Increment k, base_k_bytes, A_ptr */
    inc     %r9
    add     %r13, %rdi
    add     %r14, %r12

    jmp     .loop_k

.end_k:
    /* Multiply accumulator by alpha */
    vmulpd  %ymm0, %ymm1, %ymm1

    /* Store result to B[i, j_chunk] */
    vmovupd %ymm1, (%rcx,%rax,%rsi,32)

    /* Next j_chunk */
    inc     %rsi
    jmp     .loop_j_chunk

.end_j_chunk:
    /* Scalar tail for columns not a multiple of 4 */
    mov     %r15, %rsi
    shl     $2, %rsi          /* rsi = n_vec = n_chunks * 4 */

    cmp     %r10, %rsi
    jge     .end_scalar_tail

.loop_scalar_tail:
    /* Load B[i, j] */
    vmovsd  (%rcx,%rax,%rsi,8), %xmm1

    /* Re-initialize k loop */
    mov     %r8, %r9
    inc     %r9
    mov     %rax, %rdi
    add     %r13, %rdi
    imul    %r14, %r8, %r12
    lea     (%rdx,%r12,%r14,%r8,8), %r12

.loop_k_scalar:
    cmp     %r11, %r9
    jge     .end_k_scalar

    vmovsd  (%r12), %xmm2
    vmovsd  (%rcx,%rdi,%rsi,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    inc     %r9
    add     %r13, %rdi
    add     %r14, %r12
    jmp     .loop_k_scalar

.end_k_scalar:
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rax,%rsi,8)

    inc     %rsi
    cmp     %r10, %rsi
    jl      .loop_scalar_tail

.end_scalar_tail:
    /* Next i */
    inc     %r8
    add     %r13, %rax        /* base_i_bytes += n_bytes */
    jmp     .loop_i

.end_i:
    /* Epilogue: restore callee-saved registers */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret
