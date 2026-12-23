/* 
 * trmm: B := alpha * A^T * B
 * A is m x m unit lower triangular (row-major)
 * B is m x n (row-major, in-place)
 * Uses AVX2 (256-bit YMM registers) for 4-double vectors.
 */
.text
.globl trmm
.type trmm, @function
trmm:
    /* Save callee-saved registers */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Arguments:
     *   rdi = m
     *   rsi = n
     *   xmm0 = alpha
     *   rdx = A (const double*)
     *   rcx = B (double*)
     */
    mov     %rdi, %rbx            /* rbx = m */
    mov     %rsi, %rbp            /* rbp = n */
    mov     %rcx, %r13            /* r13 = B_row_ptr (current row of B) */

    /* Compute strides in bytes */
    mov     %rbx, %rax
    shl     $3, %rax              /* rax = m * 8 */
    mov     %rax, %r14            /* r14 = stride_A = m * 8 */

    mov     %rbp, %rax
    shl     $3, %rax              /* rax = n * 8 */
    mov     %rax, %r15            /* r15 = stride_B = n * 8 */

    /* Broadcast alpha to all 4 lanes of ymm0 (also sets xmm0 for scalar) */
    vbroadcastsd %xmm0, %ymm0

    /* vector_limit = n & ~3 (last full-vector column index) */
    mov     %rbp, %r10
    and     $-4, %r10             /* r10 = vector_limit */

    /* Initial A_k_ptr = &A[1,0] = A + stride_A (for i=0) */
    lea     (%rdx, %r14), %r12    /* r12 = A_k_ptr */

    /* Outer loop index i = 0 */
    xor     %r8, %r8              /* r8 = i */

.Louter_loop:
    /* k_count = m - i - 1 */
    mov     %rbx, %r11
    sub     %r8, %r11
    dec     %r11                  /* r11 = k_count */

    /* Vectorized column loop (j = 0, 4, 8, ... < vector_limit) */
    xor     %r9, %r9              /* r9 = j */
    cmp     %r10, %r9
    jge     .Lscalar_loop         /* skip if vector_limit == 0 */

.Lvec_loop:
    /* Load accumulator: B[i, j:j+4] */
    vmovupd (%r13, %r9, 8), %ymm1

    /* Inner k-loop over sub-diagonal elements of column i */
    test    %r11, %r11
    jle     .Lvec_scale           /* skip if k_count <= 0 */

    mov     %r11, %rcx            /* rcx = loop counter */
    mov     %r12, %rdx            /* rdx = A_ptr = &A[i+1, i] */
    lea     (%r13, %r15), %rsi    /* rsi = B_k_ptr = &B[i+1, 0] */

.Lk_loop_vec:
    vbroadcastsd (%rdx), %ymm2            /* broadcast A[k,i] */
    vmovupd (%rsi, %r9, 8), %ymm3         /* load B[k, j:j+4] */
    vmulpd  %ymm2, %ymm3, %ymm4           /* multiply */
    vaddpd  %ymm4, %ymm1, %ymm1           /* accumulate */
    add     %r14, %rdx                    /* A_ptr += stride_A */
    add     %r15, %rsi                    /* B_k_ptr += stride_B */
    dec     %rcx
    jne     .Lk_loop_vec

.Lvec_scale:
    /* Scale by alpha */
    vmulpd  %ymm0, %ymm1, %ymm1
    /* Store result back to B[i, j:j+4] */
    vmovupd %ymm1, (%r13, %r9, 8)

    add     $4, %r9
    cmp     %r10, %r9
    jl      .Lvec_loop

/* Scalar remainder loop for columns j = vector_limit .. n-1 */
.Lscalar_loop:
    cmp     %rbp, %r9
    jge     .Louter_next

    /* Load scalar accumulator B[i, j] */
    vmovsd  (%r13, %r9, 8), %xmm1

    test    %r11, %r11
    jle     .Lsca_scale

    mov     %r11, %rcx
    mov     %r12, %rdx
    lea     (%r13, %r15), %rsi

.Lk_loop_sca:
    vmovsd  (%rdx), %xmm2                 /* load A[k,i] */
    vmovsd  (%rsi, %r9, 8), %xmm3         /* load B[k,j] */
    vmulsd  %xmm2, %xmm3, %xmm4           /* multiply */
    vaddsd  %xmm4, %xmm1, %xmm1           /* accumulate */
    add     %r14, %rdx
    add     %r15, %rsi
    dec     %rcx
    jne     .Lk_loop_sca

.Lsca_scale:
    vmulsd  %xmm0, %xmm1, %xmm1           /* scale by alpha */
    vmovsd  %xmm1, (%r13, %r9, 8)         /* store */

    inc     %r9
    jmp     .Lscalar_loop

/* Advance to next row/column */
.Louter_next:
    add     %r15, %r13            /* B_row_ptr += stride_B */
    add     %r14, %r12            /* A_k_ptr += stride_A */
    add     $8, %r12              /* A_k_ptr += 8 (move to next column) */
    inc     %r8
    cmp     %rbx, %r8
    jl      .Louter_loop

/* Restore registers and return */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size trmm, .-trmm
