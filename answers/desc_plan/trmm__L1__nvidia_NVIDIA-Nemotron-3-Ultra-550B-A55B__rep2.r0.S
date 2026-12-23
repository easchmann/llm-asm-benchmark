/*  x86-64 AVX2 implementation of trmm
 *
 *  void trmm(long m, long n, double alpha,
 *            const double *A, double *B)
 *
 *  A is m×m unit lower triangular (row-major).
 *  B is m×n (row-major), overwritten with result.
 *  B[i][j] ← α · ( B[i][j] + Σ_{k=i+1}^{m-1} A[k][i]·B[k][j] )
 *
 *  GNU assembler, AT&T syntax, System V AMD64 ABI.
 */
.section .text
.align 16
.globl trmm
.type trmm, @function

trmm:
    /* -------- prologue: save callee-saved registers -------- */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* -------- argument assignment --------
     *  rdi = m, rsi = n, xmm0 = alpha, rcx = A, r8 = B
     */
    mov     %rdi, %r12        /* r12 = m */
    mov     %rsi, %r13        /* r13 = n */
    mov     %rcx, %r14        /* r14 = A */
    mov     %r8,  %r15        /* r15 = B */

    /* broadcast alpha to full ymm0 (and keep xmm0 for scalar) */
    vbroadcastsd %xmm0, %ymm0

    /* precompute constant strides (bytes) */
    lea     (%r13,%r13,1), %r10   /* r10 = 2*n */
    lea     (%r10,%r10,1), %r10   /* r10 = 4*n */
    lea     (%r10,%r10,1), %r10   /* r10 = 8*n  (n*8) */
    lea     (%r12,%r12,1), %r11   /* r11 = 2*m */
    lea     (%r11,%r11,1), %r11   /* r11 = 4*m */
    lea     (%r11,%r11,1), %r11   /* r11 = 8*m  (m*8) */

    /* n_full = n & ~3  (number of full vector columns) */
    mov     %r13, %rdx
    and     $-4, %rdx

    /* outer loop: i = 0 .. m-1 (rbx) */
    xor     %rbx, %rbx            /* i = 0 */

.outer_loop:
    cmp     %r12, %rbx
    jge     .done

    /* k_count = m - i - 1 */
    mov     %r12, %rax
    sub     %rbx, %rax
    dec     %rax
    mov     %rax, %rbp            /* rbp = k_count */

    /* base_A_ptr_k = A + (i+1)*m*8 + i*8 */
    mov     %rbx, %rax
    inc     %rax                  /* i+1 */
    imul    %r11, %rax            /* (i+1)*m*8 */
    lea     (%r14,%rax), %r8      /* A + (i+1)*m*8 */
    lea     (%r8,%rbx,8), %r8     /* + i*8 */

    /* base_B_row_ptr = B + (i+1)*n*8 */
    mov     %rbx, %rax
    inc     %rax
    imul    %r10, %rax            /* (i+1)*n*8 */
    lea     (%r15,%rax), %r9

    /* row_i_ptr = B + i*n*8 (for scale-only path) */
    mov     %rbx, %rax
    imul    %r10, %rax
    lea     (%r15,%rax), %rdi

    /* if k_count <= 0 → scale-only */
    test    %rbp, %rbp
    jle     .scale_only

    /* -------- vector column loop (j = 0,4,8,...) -------- */
    xor     %rsi, %rsi            /* j = 0 */
    jmp     .vec_loop_entry

.vec_loop:
    /* load accumulator B[i][j..j+3] */
    vmovupd (%rdi,%rsi,8), %ymm1

    /* initialize k-loop pointers */
    mov     %r8, %rcx             /* A_ptr = base_A_ptr_k */
    lea     (%r9,%rsi,8), %rdi    /* B_row_ptr = base_B_row_ptr + j*8 (overwrite rdi) */
    mov     %rbp, %rax            /* k_counter = k_count */

.k_loop:
    vbroadcastsd (%rcx), %ymm2    /* broadcast A[k][i] */
    vmovupd      (%rdi), %ymm3    /* load B[k][j..j+3] */
    vfmadd231pd  %ymm2, %ymm3, %ymm1  /* acc += A[k][i] * B[k][j..j+3] */
    add     %r11, %rcx            /* A_ptr += m*8 */
    add     %r10, %rdi            /* B_row_ptr += n*8 */
    dec     %rax
    jnz     .k_loop

    /* multiply by alpha and store */
    vmulpd  %ymm0, %ymm1, %ymm1
    /* recompute row_i_ptr for store */
    lea     (%r15,%rbx,8), %rdi   /* B + i*8? wait: row_i_ptr = B + i*n*8 */
    /* Correct: row_i_ptr = r15 + rbx * r10 */
    lea     (%r15,%rbx,8), %rax   /* tmp = B + i*8 (wrong) */
    /* We need i*n*8. Since r10 = n*8, we can do: */
    mov     %rbx, %rax
    imul    %r10, %rax
    lea     (%r15,%rax), %rdi     /* row_i_ptr */
    vmovupd %ymm1, (%rdi,%rsi,8)

    add     $4, %rsi              /* j += 4 */

.vec_loop_entry:
    cmp     %rdx, %rsi
    jl      .vec_loop

    /* -------- scalar tail columns -------- */
.scalar_tail:
    cmp     %r13, %rsi
    jge     .next_i

    /* load scalar B[i][j] */
    mov     %rbx, %rax
    imul    %r10, %rax
    lea     (%r15,%rax), %rdi     /* row_i_ptr */
    movsd   (%rdi,%rsi,8), %xmm1

    /* k-loop scalar */
    mov     %r8, %rcx
    lea     (%r9,%rsi,8), %rdi    /* B_row_ptr */
    mov     %rbp, %rax

.scalar_k_loop:
    movsd   (%rcx), %xmm2
    mulsd   (%rdi), %xmm2
    addsd   %xmm2, %xmm1
    add     %r11, %rcx
    add     %r10, %rdi
    dec     %rax
    jnz     .scalar_k_loop

    mulsd   %xmm0, %xmm1          /* multiply by alpha */
    /* store */
    mov     %rbx, %rax
    imul    %r10, %rax
    lea     (%r15,%rax), %rdi
    movsd   %xmm1, (%rdi,%rsi,8)

    inc     %rsi
    jmp     .scalar_tail

    /* -------- scale-only path (k_count <= 0) -------- */
.scale_only:
    /* rdi already holds row_i_ptr */
    xor     %rsi, %rsi

.scale_vec_loop:
    cmp     %rdx, %rsi
    jge     .scale_scalar_tail
    vmovupd (%rdi,%rsi,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rsi,8)
    add     $4, %rsi
    jmp     .scale_vec_loop

.scale_scalar_tail:
    cmp     %r13, %rsi
    jge     .next_i
    movsd   (%rdi,%rsi,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdi,%rsi,8)
    inc     %rsi
    jmp     .scale_scalar_tail

.next_i:
    inc     %rbx
    jmp     .outer_loop

.done:
    /* -------- epilogue -------- */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size trmm, .-trmm
