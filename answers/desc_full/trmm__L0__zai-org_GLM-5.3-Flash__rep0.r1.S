/* void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * System V AMD64: m -> rdi, n -> rsi, alpha -> xmm0, A -> rcx, B -> r8
 *
 * Computes (row-major, A unit lower triangular):
 *   for i in [0,m): for j in [0,n):
 *       B[i,j] = alpha * (B[i,j] + sum_{k>i} A[k,i] * B[k,j])
 *
 * Implemented row-wise on B: for each row i of B, accumulate
 * B_i += A[k,i] * B_k for k = i+1..m-1, then scale row i by alpha.
 * Vectorized with AVX (256-bit) across the columns, with scalar tails.
 *
 * NOTE: the destination row pointer r11 is recomputed at the top of
 * every k iteration (it advances during the cache-line-by-cache-line
 * axpy processing below and must be reset before reuse).
 */

    .text
    .globl trmm
    .type  trmm, @function
trmm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r13          /* r13 = m */
    mov     %rsi, %r12          /* r12 = n */
    mov     %rcx, %r14          /* r14 = A */
    mov     %r8,  %r15          /* r15 = B */

    /* broadcast alpha into ymm3 (persistent); xmm3 lane 0 = alpha */
    vbroadcastsd %xmm0, %ymm3

    xor     %r9d, %r9d          /* i = 0 */
.Li_loop:
    cmp     %r13, %r9
    jge     .Ldone

    /* rbp = i * n  (element offset of row i within B) */
    mov     %r9,  %rax
    imul    %r12, %rax
    mov     %rax, %rbp

    /* k = i+1 .. m-1 */
    lea     1(%r9), %r10
.Lk_loop:
    cmp     %r13, %r10
    jge     .Lk_end

    /* broadcast a = A[k*m + i] into ymm1 */
    mov     %r10, %rax
    imul    %r13, %rax
    add     %r9,  %rax
    shl     $3,   %rax
    vbroadcastsd (%r14,%rax), %ymm1

    /* rax = k * n (element offset of row k within B) */
    mov     %r10, %rax
    imul    %r12, %rax

    /* r11 = &B[i*n], rdx = &B[k*n] (reset each k iteration!) */
    lea     (%r15,%rbp,8), %r11
    lea     (%r15,%rax,8), %rdx

    /* axpy: B_i += a * B_k over n doubles */
    mov     %r12, %rbx
.Lax_vec:
    cmp     $4, %rbx
    jb      .Lax_pair
    vmovupd (%r11), %ymm0
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)
    add     $32, %r11
    add     $32, %rdx
    sub     $4,  %rbx
    jmp     .Lax_vec
.Lax_pair:
    cmp     $2, %rbx
    jb      .Lax_single
    vmovupd (%r11), %xmm0
    vmovupd (%rdx), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vmovupd %xmm0, (%r11)
    add     $16, %r11
    add     $16, %rdx
    sub     $2,  %rbx
.Lax_single:
    test    %rbx, %rbx
    jz      .Lax_end
    vmovsd  (%rdx), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  (%r11), %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)
.Lax_end:
    inc     %r10
    jmp     .Lk_loop

.Lk_end:
    /* scale row i by alpha: r11 = B + i*n, count n */
    lea     (%r15,%rbp,8), %r11
    mov     %r12, %rbx
.Lsc_vec:
    cmp     $4, %rbx
    jb      .Lsc_pair
    vmovupd (%r11), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)
    add     $32, %r11
    sub     $4,  %rbx
    jmp     .Lsc_vec
.Lsc_pair:
    cmp     $2, %rbx
    jb      .Lsc_single
    vmovupd (%r11), %xmm0
    vmulpd  %xmm3, %xmm0, %xmm0
    vmovupd %xmm0, (%r11)
    add     $16, %r11
    sub     $2,  %rbx
.Lsc_single:
    test    %rbx, %rbx
    jz      .Lsc_end
    vmulsd  (%r11), %xmm3, %xmm0
    vmovsd  %xmm0, (%r11)
.Lsc_end:
    inc     %r9
    jmp     .Li_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size trmm, .-trmm
