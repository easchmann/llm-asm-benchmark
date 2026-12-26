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
    mov     %rdi, %r13        /* r13 = m */
    mov     %rsi, %r12        /* r12 = n */
    mov     %rdx, %r14        /* r14 = A_base */
    mov     %rcx, %r15        /* r15 = B_base */

    /* Broadcast alpha to ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* Precompute constants */
    mov     %r12, %rbp        /* rbp = n */
    shl     $3, %rbp          /* rbp = n_bytes = n*8 */
    mov     %r13, %r9         /* r9 = m */
    shl     $3, %r9           /* r9 = m_bytes = m*8 */

    /* Initialize i = 0 */
    xor     %rbx, %rbx        /* rbx = i */
    mov     %r15, %rax        /* rax = base_B_i = B_base */

.loop_i:
    cmp     %r13, %rbx
    jge     .end_i

    /* Compute initial_A_k_i = A_base + i*8 + (i+1)*m_bytes into r8 */
    lea     (%r14,%rbx,8), %r8
    mov     %rbx, %rdx
    inc     %rdx
    imul    %r9, %rdx
    add     %rdx, %r8

    /* j_chunk = 0 */
    xor     %rdi, %rdi        /* rdi = j_chunk */

.loop_j_chunk:
    /* Compute n_chunks = n/4 into r10 */
    mov     %r12, %r10
    shr     $2, %r10
    cmp     %r10, %rdi
    jge     .end_j_chunk

    /* j_chunk_offset = j_chunk * 32 (4 doubles * 8 bytes) */
    mov     %rdi, %rdx
    shl     $5, %rdx          /* rdx = j_chunk * 32 */

    /* running_A_k_i = initial_A_k_i */
    mov     %r8, %r11

    /* running_B_k_ptr = base_B_i + n_bytes + j_chunk_offset */
    lea     (%rax,%rbp), %r10
    add     %rdx, %r10

    /* Load B[i, j_chunk] (4 doubles) */
    vmovupd (%rax,%rdx), %ymm1

    /* k = i + 1 */
    mov     %rbx, %rsi
    inc     %rsi              /* rsi = k */

.loop_k:
    cmp     %r13, %rsi
    jge     .end_k

    /* Load A[k,i] (scalar) and broadcast to ymm2 */
    vmovsd  (%r11), %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* Load B[k, j_chunk] (4 doubles) */
    vmovupd (%r10), %ymm3

    /* ymm1 += ymm2 * ymm3 */
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    /* Increment k, running_B_k_ptr, running_A_k_i */
    inc     %rsi
    add     %rbp, %r10        /* running_B_k_ptr += n_bytes */
    add     %r9, %r11         /* running_A_k_i += m_bytes */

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
    /* j = (n/4)*4 */
    mov     %r12, %rdi
    shr     $2, %rdi
    shl     $2, %rdi          /* rdi = j = n_vec */
    cmp     %r12, %rdi
    jge     .end_scalar_tail

.loop_scalar_tail:
    /* B[i, j] pointer */
    lea     (%rax,%rdi,8), %rcx
    vmovsd  (%rcx), %xmm1     /* Load B[i, j] */

    /* running_A_k_i = initial_A_k_i */
    mov     %r8, %r11

    /* running_B_k_ptr = base_B_i + n_bytes + j*8 */
    lea     (%rax,%rbp), %r10
    lea     (%r10,%rdi,8), %r10

    /* k = i + 1 */
    mov     %rbx, %rsi
    inc     %rsi              /* rsi = k */

.loop_k_scalar:
    cmp     %r13, %rsi
    jge     .end_k_scalar

    /* Load A[k,i] */
    vmovsd  (%r11), %xmm2

    /* Load B[k, j] */
    vmovsd  (%r10), %xmm3

    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    inc     %rsi
    add     %rbp, %r10        /* running_B_k_ptr += n_bytes */
    add     %r9, %r11         /* running_A_k_i += m_bytes */
    jmp     .loop_k_scalar

.end_k_scalar:
    vmulsd  %xmm0, %xmm1, %xmm1
    lea     (%rax,%rdi,8), %rcx
    vmovsd  %xmm1, (%rcx)

    inc     %rdi
    cmp     %r12, %rdi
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
