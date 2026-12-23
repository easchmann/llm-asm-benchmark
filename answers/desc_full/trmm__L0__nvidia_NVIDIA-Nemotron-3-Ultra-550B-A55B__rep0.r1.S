.globl trmm
.type trmm, @function
trmm:
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r11        /* m */
    mov     %rsi, %r10        /* n */
    /* xmm0 = alpha */
    /* rdx = A */
    /* rcx = B */

    vbroadcastsd %xmm0, %ymm0

    mov     %r10, %r13
    shl     $3, %r13          /* n_bytes = n*8 */
    mov     %r11, %r14
    shl     $3, %r14          /* m_bytes = m*8 */

    mov     %r10, %r15
    add     $3, %r15
    shr     $2, %r15          /* n_chunks = (n+3)/4 */

    xor     %r8, %r8          /* i = 0 */
    mov     %rcx, %rax        /* base_B_i = B */

.loop_i:
    cmp     %r11, %r8
    jge     .end_i

    /* A_col_i = A + i*8 */
    lea     (%rdx,%r8,8), %r12

    xor     %rsi, %rsi        /* j_chunk = 0 */

.loop_j_chunk:
    cmp     %r15, %rsi
    jge     .end_j_chunk

    /* j_chunk_offset = j_chunk * 32 */
    mov     %rsi, %rdi
    shl     $5, %rdi          /* rdi = j_chunk * 32 */

    /* B_i_vec_ptr = base_B_i + j_chunk_offset */
    lea     (%rax,%rdi), %r9

    /* Load B[i, j_chunk] */
    vmovupd (%r9), %ymm1

    /* k = i + 1 */
    mov     %r8, %r9
    inc     %r9

    /* base_B_k = base_B_i + n_bytes */
    lea     (%rax,%r13), %rbx

    /* A_k_i = A_col_i + m_bytes */
    lea     (%r12,%r14), %r12

.loop_k:
    cmp     %r11, %r9
    jge     .end_k

    /* Load A[k,i] */
    vmovsd  (%r12), %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* B_k_vec_ptr = base_B_k + j_chunk_offset */
    lea     (%rbx,%rdi), %rdx

    /* Load B[k, j_chunk] */
    vmovupd (%rdx), %ymm3

    /* ymm1 += ymm2 * ymm3 */
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    /* Increment k, base_B_k, A_k_i */
    inc     %r9
    add     %r13, %rbx
    add     %r14, %r12

    jmp     .loop_k

.end_k:
    /* Multiply by alpha */
    vmulpd  %ymm0, %ymm1, %ymm1

    /* Store to B[i, j_chunk] */
    vmovupd %ymm1, (%rax,%rdi)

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
    /* j = rsi */
    lea     (%rax,%rsi,8), %rdi
    vmovsd  (%rcx,%rdi), %xmm1

    mov     %r8, %r9
    inc     %r9
    lea     (%rax,%r13), %rbx
    lea     (%rdx,%r8,8), %r12
    add     %r14, %r12

.loop_k_scalar:
    cmp     %r11, %r9
    jge     .end_k_scalar

    vmovsd  (%r12), %xmm2
    lea     (%rbx,%rsi,8), %rdi
    vmovsd  (%rcx,%rdi), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    inc     %r9
    add     %r13, %rbx
    add     %r14, %r12
    jmp     .loop_k_scalar

.end_k_scalar:
    vmulsd  %xmm0, %xmm1, %xmm1
    lea     (%rax,%rsi,8), %rdi
    vmovsd  %xmm1, (%rcx,%rdi)

    inc     %rsi
    cmp     %r10, %rsi
    jl      .loop_scalar_tail

.end_scalar_tail:
    inc     %r8
    add     %r13, %rax
    jmp     .loop_i

.end_i:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret
