/* gemm: C = alpha*A*B + beta*C
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * System V AMD64:
 *   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
 *   rcx = C, r8 = A, r9 = B
 *
 * Uses SSE2 only. Step 1 scales C by beta. Step 2 runs an i-k-j loop:
 * for each A[i,k], it adds alpha*A[i,k] * B[k,:] into C[i,:], two doubles
 * at a time with a scalar tail for odd nj.
 */

    .text
    .globl gemm
    .type  gemm, @function

gemm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Broadcast alpha into xmm14 and beta into xmm15 */
    movapd  %xmm0, %xmm14
    unpcklpd %xmm14, %xmm14          /* xmm14 = (alpha, alpha) */
    movapd  %xmm1, %xmm15
    unpcklpd %xmm15, %xmm15          /* xmm15 = (beta, beta) */

    /* ---- Step 1: C[p] *= beta for p in [0, ni*nj) ---- */
    mov     %rdi, %rbx
    imul    %rsi, %rbx               /* rbx = ni*nj */
    xor     %r10, %r10               /* r10 = p */

.Lsc2:
    mov     %r10, %rax
    add     $2, %rax
    cmp     %rbx, %rax
    ja      .Lsc1                    /* fewer than 2 elements left */
    movupd  (%rcx,%r10,8), %xmm2
    mulpd   %xmm15, %xmm2
    movupd  %xmm2, (%rcx,%r10,8)
    add     $2, %r10
    jmp     .Lsc2

.Lsc1:
    cmp     %rbx, %r10
    jae     .Lsc_done
    movsd   (%rcx,%r10,8), %xmm2
    mulsd   %xmm15, %xmm2
    movsd   %xmm2, (%rcx,%r10,8)
    inc     %r10
    jmp     .Lsc1

.Lsc_done:

    /* ---- Step 2: accumulate alpha*A*B into C ---- */
    mov     %rsi, %rbp
    shl     $3, %rbp                 /* rbp = nj*8, byte stride of B rows */
    xor     %r10, %r10               /* r10 = i */

.Li:
    cmp     %rdi, %r10
    jge     .Ldone

    /* r13 = &C[i*nj], r14 = &A[i*nk] */
    mov     %r10, %rax
    imul    %rsi, %rax
    lea     (%rcx,%rax,8), %r13
    mov     %r10, %rax
    imul    %rdx, %rax
    lea     (%r8,%rax,8), %r14

    xor     %r11, %r11               /* r11 = k */
    mov     %r9, %r15                /* r15 = &B[0][0] */

.Lk:
    cmp     %rdx, %r11
    jge     .Lk_end

    /* xmm2 = (alpha*A[i,k], alpha*A[i,k]) */
    movsd   (%r14,%r11,8), %xmm2
    mulsd   %xmm14, %xmm2
    unpcklpd %xmm2, %xmm2

    /* j loop, two elements per iteration */
    xor     %r12, %r12               /* r12 = j */
    mov     %rsi, %rax
    and     $-2, %rax                /* rax = nj rounded down to even */

.Lj2:
    cmp     %rax, %r12
    jge     .Lj_tail
    movupd  (%r15,%r12,8), %xmm3     /* B[k, j..j+1] */
    mulpd   %xmm2, %xmm3
    movupd  (%r13,%r12,8), %xmm4     /* C[i, j..j+1] */
    addpd   %xmm3, %xmm4
    movupd  %xmm4, (%r13,%r12,8)
    add     $2, %r12
    jmp     .Lj2

.Lj_tail:
    cmp     %rsi, %r12
    jge     .Lj_done
    movsd   (%r15,%r12,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   (%r13,%r12,8), %xmm3
    movsd   %xmm3, (%r13,%r12,8)

.Lj_done:
    add     %rbp, %r15               /* next row of B */
    inc     %r11
    jmp     .Lk

.Lk_end:
    inc     %r10
    jmp     .Li

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
