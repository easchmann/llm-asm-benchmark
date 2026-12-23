/* gemm: C = alpha * A * B + beta * C
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * SysV AMD64 arg mapping:
 *   ni    -> rdi
 *   nj    -> rsi
 *   nk    -> rdx
 *   alpha -> xmm0
 *   beta  -> xmm1
 *   C     -> rcx
 *   A     -> r8
 *   B     -> r9
 */

    .text
    .globl gemm
    .type gemm,@function
gemm:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12      # r12 = ni
    mov     %rsi, %r13      # r13 = nj
    mov     %rdx, %r14      # r14 = nk
    mov     %rcx, %r15      # r15 = current C row pointer
    mov     %r8,  %rbx      # rbx = current A row pointer
    /* %r9 already holds B base pointer; leave it untouched (constant) */

    /* row strides in bytes */
    mov     %r13, %r10      # r10 = nj * 8
    shl     $3, %r10
    mov     %r14, %r11      # r11 = nk * 8
    shl     $3, %r11

    test    %r12, %r12
    jle     .Lgemm_done

.Lgemm_i:
    /* ---- scale this row of C by beta: C[j] *= beta ---- */
    mov     %r15, %rax
    mov     %r13, %rcx       # j counter = nj  (nj >= 1)
.Lgemm_scale:
    movsd   (%rax), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .Lgemm_scale

    /* ---- accumulate alpha * A * B into this row of C ---- */
    mov     %rbx, %rdx        # a_ptr = start of A row i
    mov     %r9,  %rdi        # b_ptr = start of B row 0
    mov     %r14, %rsi        # k counter = nk (nk >= 1)

.Lgemm_k:
    movsd   (%rdx), %xmm2     # xmm2 = A[i,k]
    mulsd   %xmm0, %xmm2      # xmm2 = alpha * A[i,k]

    mov     %r15, %rax        # c_ptr = start of C row i
    mov     %rdi, %rcx        # b_j_ptr = B row k
    mov     %r13, %r8         # j counter = nj (nj >= 1)

.Lgemm_j:
    movsd   (%rcx), %xmm3     # xmm3 = B[k,j]
    mulsd   %xmm2, %xmm3      # xmm3 = alpha * A[i,k] * B[k,j]
    movsd   (%rax), %xmm4     # xmm4 = C[i,j]
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rax)     # C[i,j] += alpha*A[i,k]*B[k,j]

    addq    $8, %rax
    addq    $8, %rcx
    decq    %r8
    jnz     .Lgemm_j

    addq    $8, %rdx          # next element in A row (next k)
    addq    %r10, %rdi        # next B row (k+1)
    decq    %rsi
    jnz     .Lgemm_k

    /* advance to next row i */
    addq    %r10, %r15        # C row += nj*8
    addq    %r11, %rbx        # A row += nk*8
    decq    %r12
    jnz     .Lgemm_i

.Lgemm_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size gemm, .-gemm
