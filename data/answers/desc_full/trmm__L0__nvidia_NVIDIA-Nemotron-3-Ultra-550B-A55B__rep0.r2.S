.globl trmm
.type trmm, @function
trmm:
    /* Prologue: save callee-saved registers */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Arguments (System V AMD64):
       rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    */
    mov     %rdi, %r12        /* r12 = m */
    mov     %rsi, %r13        /* r13 = n */
    mov     %rdx, %r14        /* r14 = A_base */
    mov     %rcx, %r15        /* r15 = B_base */

    /* Broadcast alpha to ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* Precompute constants */
    mov     %r13, %rbp        /* rbp = n */
    shl     $3, %rbp          /* rbp = n_bytes = n*8 */
    mov     %r12, %r9         /* r9 = m */
    shl     $3, %r9           /* r9 = m_bytes = m*8 */
    mov     %r13, %r8         /* r8 = n */
    shr     $2, %r8           /* r8 = n_chunks = n/4 (full vector chunks) */

    /* Initialize i = 0 */
    xor     %rbx, %rbx        /* rbx = i */
    mov     %r15, %rax        /* rax = base_B_i = B_base */

.loop_i:
    cmp     %r12, %rbx
    jge     .end_i

    /* j_chunk = 0 */
    xor     %rdi, %rdi        /* rdi = j_chunk */

.loop_j_chunk:
    cmp     %r8, %rdi
    jge     .end_j_chunk

    /* j_chunk_offset = j_chunk * 32 (4 doubles * 8 bytes) */
    mov     %rdi, %rdx
    shl     $5, %rdx          /* rdx = j_chunk * 32 */

    /* B_i_vec_ptr = base_B_i + j_chunk_offset */
    lea     (%rax,%rdx), %rcx

    /* Load B[i, j_chunk] (4 doubles) */
    vmovupd (%rcx), %ymm1

    /* k = i + 1 */
    mov     %rbx, %rsi
    inc     %rsi              /* rsi = k */

    /* base_B_k = base_B_i + n_bytes */
    lea     (%rax,%rbp), %r10 /* r10 = base_B_k */

    /* A_col_i = A_base + i*8 */
    lea     (%r14,%rbx,8), %r11
    /* A_k_i = A_col_i + m_bytes (points to A[i+1, i]) */
    add     %r9, %r11         /* r11 = A_k_i */

.loop_k:
    cmp     %r12, %rsi
    jge     .end_k

    /* Load A[k,i] (scalar) and broadcast to ymm2 */
    vmovsd  (%r11), %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* B_k_vec_ptr = base_B_k + j_chunk_offset */
    lea     (%r10,%rdx), %rcx

    /* Load B[k, j_chunk] (4 doubles) */
    vmovupd (%rcx), %ymm3

    /* ymm1 += ymm2 * ymm3 */
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    /* Increment k, base_B_k, A_k_i */
    inc     %rsi
    add     %rbp, %r10        /* base_B_k += n_bytes */
    add     %r9, %r11         /* A_k_i += m_bytes */

    jmp     .loop_k

.end_k:
    /* Multiply by alpha */
    vmulpd  %ymm0, %ymm1, %ymm1

    /* Store to B[i, j_chunk] */
    vmovupd %ymm1, (%rax,%rdx)

    /* Next j_chunk */
    inc     %rdi
    jmp     .loop_j_chunk

.end_j_chunk:
    /* Scalar tail for columns not a multiple of 4 */
    /* j = n_chunks * 4 */
    mov     %r8, %rdi
    shl     $2, %rdi          /* rdi = j = n_vec */
    cmp     %r13, %rdi
    jge     .end_scalar_tail

.loop_scalar_tail:
    /* B[i, j] pointer */
    lea     (%rax,%rdi,8), %rcx
    vmovsd  (%rcx), %xmm1     /* Load B[i, j] */

    /* k = i + 1 */
    mov     %rbx, %rsi
    inc     %rsi              /* rsi = k */

    /* base_B_k = base_B_i + n_bytes */
    lea     (%rax,%rbp), %r10

    /* A_col_i = A_base + i*8 */
    lea     (%r14,%rbx,8), %r11
    /* A_k_i = A_col_i + m_bytes */
    add     %r9, %r11

.loop_k_scalar:
    cmp     %r12, %rsi
    jge     .end_k_scalar

    /* Load A[k,i] */
    vmovsd  (%r11), %xmm2

    /* Load B[k, j] : base_B_k + j*8 */
    lea     (%r10,%rdi,8), %rcx
    vmovsd  (%rcx), %xmm3

    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    inc     %rsi
    add     %rbp, %r10        /* base_B_k += n_bytes */
    add     %r9, %r11         /* A_k_i += m_bytes */
    jmp     .loop_k_scalar

.end_k_scalar:
    vmulsd  %xmm0, %xmm1, %xmm1
    lea     (%rax,%rdi,8), %rcx
    vmovsd  %xmm1, (%rcx)

    inc     %rdi
    cmp     %r13, %rdi
    jl      .loop_scalar_tail

.end_scalar_tail:
    /* Next i */
    inc     %rbx
    add     %rbp, %rax        /* base_B_i += n_bytes */
    jmp     .loop_i

.end_i:
    /* Epilogue: restore callee-saved registers */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
