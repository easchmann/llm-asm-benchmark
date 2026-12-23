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

    /* precompute constant strides (bytes) using imul to avoid lea chains */
    mov     %r13, %r10        /* r10 = n */
    imul    $8, %r10          /* r10 = n*8  (row stride of B) */
    mov     %r12, %r11        /* r11 = m */
    imul    $8, %r11          /* r11 = m*8  (row stride of A) */

    /* n_full = n & ~3  (number of full vector columns) */
    mov     %r13, %rdx
    and     $-4, %rdx

    /* outer loop: i = 0 .. m-1 (rbx) */
    xor     %rbx, %rbx        /* i = 0 */

.outer_loop:
    cmp     %r12, %rbx
    jge     .done

    /* k_count = m - i - 1 */
    mov     %r12, %rax
    sub     %rbx, %rax
    dec     %rax
    mov     %rax, %rbp        /* rbp = k_count */

    /* base_A_ptr_k = A + (i+1)*m*8 + i*8 */
    mov     %rbx, %rax
    inc     %rax              /* i+1 */
    imul    %r11, %rax        /* (i+1)*m*8 */
    lea     (%r14,%rax), %r8  /* A + (i+1)*m*8 */
    lea     (%r8,%rbx,8), %r8 /* + i*8 */

    /* base_B_row_ptr = B + (i+1)*n*8 */
    mov     %rbx, %rax
    inc     %rax
    imul    %r10, %rax        /* (i+1)*n*8 */
    lea     (%r15,%rax), %r9

    /* row_i_ptr = B + i*n*8 */
    mov     %rbx, %rax
    imul    %r10, %rax
    lea     (%r15,%rax), %rdi

    /* if k_count <= 0 → scale-only */
    test    %rbp, %rbp
    jle     .scale_only

    /* -------- vector column loop (j = 0,4,8,...) -------- */
    xor     %rsi, %rsi        /* j = 0 */

.vec_loop:
    /* load accumulator B[i][j..j+3] */
    vmovupd (%rdi,%rsi,8), %ymm1

    /* initialize k-loop pointers */
    mov     %r8, %rcx         /* A_ptr = base_A_ptr_k */
    lea     (%r9,%rsi,8), %rax/* B_row_ptr = base_B_row_ptr + j*8 */
    mov     %rbp, %rdi        /* k_counter = k_count (reuse rdi as counter) */

.k_loop:
    vbroadcastsd (%rcx), %ymm2    /* broadcast A[k][i] */
    vmovupd      (%rax), %ymm3    /* load B[k][j..j+3] */
    vfmadd231pd  %ymm2, %ymm3, %ymm1  /* acc += A[k][i] * B[k][j..j+3] */
    add     %r11, %rcx            /* A_ptr += m*8 */
    add     %r10, %rax            /* B_row_ptr += n*8 */
    dec     %rdi
    jnz     .k_loop

    /* multiply by alpha and store */
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rsi,8)  /* store to B[i][j..j+3] (rdi is row_i_ptr) */

    add     $4, %rsi
    cmp     %rdx, %rsi
    jl      .vec_loop

    /* -------- scalar tail columns -------- */
.scalar_tail:
    cmp     %r13, %rsi
    jge     .next_i

    /* load scalar B[i][j] */
    movsd   (%rdi,%rsi,8), %xmm1  /* rdi is row_i_ptr */

    /* k-loop scalar */
    mov     %r8, %rcx
    lea     (%r9,%rsi,8), %rax
    mov     %rbp, %rdi            /* k_counter */

.scalar_k_loop:
    movsd   (%rcx), %xmm2
    mulsd   (%rax), %xmm2
    addsd   %xmm2, %xmm1
    add     %r11, %rcx
    add     %r10, %rax
    dec     %rdi
    jnz     .scalar_k_loop

    mulsd   %xmm0, %xmm1          /* multiply by alpha */
    movsd   %xmm1, (%rdi,%rsi,8)  /* store (rdi is row_i_ptr) */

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
