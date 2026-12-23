/* void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * System V AMD64 register usage on entry:
 *   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
 *   rcx = C, r8 = A, r9 = B
 *
 * Operation order matches the reference C code exactly (no FMA):
 *   C[i][j] *= beta;
 *   for k: a = alpha * A[i][k]; C[i][j] += a * B[k][j];
 * so results are bit-identical to the scalar reference.
 */

    .text
    .globl gemm
    .type  gemm, @function

gemm:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Broadcast alpha (xmm0) and beta (xmm1) into both lanes. */
    unpcklpd %xmm0, %xmm0
    unpcklpd %xmm1, %xmm1

    /* r13 = nj rounded down to an even count (vector bound). */
    mov     %rsi, %r13
    and     $-2, %r13

    xor     %r10, %r10              /* i = 0 */

.Li:
    cmp     %rdi, %r10
    jge     .Ldone

    /* r11 = &C[i*nj] */
    mov     %r10, %rax
    imul    %rsi, %rax
    lea     (%rcx,%rax,8), %r11

    /* r12 = &A[i*nk] */
    mov     %r10, %rax
    imul    %rdx, %rax
    lea     (%r8,%rax,8), %r12

    /* ---- C_row *= beta ---- */
    xor     %rbx, %rbx              /* j = 0 */
.Lbs_v:
    cmp     %r13, %rbx
    jge     .Lbs_t
    movupd  (%r11,%rbx,8), %xmm2
    mulpd   %xmm1, %xmm2
    movupd  %xmm2, (%r11,%rbx,8)
    add     $2, %rbx
    jmp     .Lbs_v
.Lbs_t:
    cmp     %rsi, %rbx
    jge     .Lbs_done
    movsd   (%r11,%rbx,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%r11,%rbx,8)
    inc     %rbx
    jmp     .Lbs_t
.Lbs_done:

    /* ---- for k: C_row += (alpha*A[i][k]) * B[k][:] ---- */
    xor     %r14, %r14              /* k = 0 */
.Lk:
    cmp     %rdx, %r14
    jge     .Lk_end

    /* xmm2 = broadcast(alpha * A[i*nk + k]) */
    movsd   (%r12,%r14,8), %xmm2
    mulsd   %xmm0, %xmm2
    unpcklpd %xmm2, %xmm2

    /* r15 = &B[k*nj] */
    mov     %r14, %rax
    imul    %rsi, %rax
    lea     (%r9,%rax,8), %r15

    xor     %rbx, %rbx              /* j = 0 */
.Lj_v:
    cmp     %r13, %rbx
    jge     .Lj_t
    movupd  (%r15,%rbx,8), %xmm3   /* B[k][j..j+1] */
    mulpd   %xmm2, %xmm3           /* a * B */
    movupd  (%r11,%rbx,8), %xmm4   /* C[i][j..j+1] */
    addpd   %xmm3, %xmm4
    movupd  %xmm4, (%r11,%rbx,8)
    add     $2, %rbx
    jmp     .Lj_v
.Lj_t:
    cmp     %rsi, %rbx
    jge     .Lk_next
    movsd   (%r15,%rbx,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   (%r11,%rbx,8), %xmm3
    movsd   %xmm3, (%r11,%rbx,8)
    inc     %rbx
    jmp     .Lj_t

.Lk_next:
    inc     %r14
    jmp     .Lk
.Lk_end:

    inc     %r10
    jmp     .Li

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size  gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
