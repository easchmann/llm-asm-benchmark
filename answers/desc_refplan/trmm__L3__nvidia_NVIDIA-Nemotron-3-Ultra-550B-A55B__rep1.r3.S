/* trmm.S: x86-64 AVX implementation of unit lower triangular matrix transpose multiply.
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 * A is m×m unit lower triangular (diagonal = 1, only entries below diagonal used).
 * B is m×n, row-major. Overwrites B with alpha * A^T * B.
 * System V AMD64 ABI, GNU assembler, AT&T syntax.
 */

.text
.balign 16
.globl trmm
.type trmm, @function

trmm:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12

    /* Broadcast alpha to all lanes of ymm0 */
    vbroadcastsd  %xmm0, %ymm0          # ymm0 = alpha (all 4 lanes)

    /* r12 = n & -4 (vector loop limit in elements) */
    movq    %rsi, %r12
    andq    $-4, %r12

    /* i = 0, row_i_ptr = B */
    xorq    %r9, %r9                    # r9 = i
    movq    %rcx, %r8                   # r8 = B + i*n*8

.L_i_loop:
    cmpq    %rdi, %r9                   # compare i with m
    jge     .L_i_loop_end

    /* k = i+1 */
    movq    %r9, %r11
    incq    %r11                        # r11 = k
    cmpq    %rdi, %r11
    jge     .L_k_loop_end               # no k iterations if i == m-1

    /* row_k_ptr = row_i_ptr + n*8 */
    leaq    (%r8,%rsi,8), %r10          # r10 = B + (i+1)*n*8

    /* A_ptr = A + ((i+1)*m + i)*8 */
    movq    %r9, %rax
    incq    %rax                        # i+1
    imulq   %rdi, %rax                  # (i+1)*m
    addq    %r9, %rax                   # +i
    shlq    $3, %rax                    # *8
    addq    %rdx, %rax                  # +A base

.L_k_loop:
    /* Broadcast A[k][i] to ymm2 */
    vbroadcastsd  (%rax), %ymm2

    /* Vectorized j loop (4 doubles per iteration) */
    xorq    %rbx, %rbx                  # j = 0
    jmp     .L_j_vec_cond
.L_j_vec:
    vmovupd (%r10,%rbx,8), %ymm3        # load B[k][j:j+4]
    vmulpd  %ymm2, %ymm3, %ymm3         # multiply by A[k][i]
    vaddpd  (%r8,%rbx,8), %ymm3, %ymm4  # add to B[i][j:j+4]
    vmovupd %ymm4, (%r8,%rbx,8)         # store back
    addq    $4, %rbx
.L_j_vec_cond:
    cmpq    %r12, %rbx
    jl      .L_j_vec

    /* Scalar tail for j */
    cmpq    %rsi, %rbx
    jge     .L_k_loop_next
    vmovsd  (%rax), %xmm6               # scalar A[k][i]
.L_j_scalar:
    movsd   (%r10,%rbx,8), %xmm5
    mulsd   %xmm6, %xmm5
    addsd   (%r8,%rbx,8), %xmm5
    movsd   %xmm5, (%r8,%rbx,8)
    incq    %rbx
    cmpq    %rsi, %rbx
    jl      .L_j_scalar

.L_k_loop_next:
    incq    %r11                        # k++
    cmpq    %rdi, %r11
    jge     .L_k_loop_end
    leaq    (%rax,%rdi,8), %rax         # A_ptr += m*8
    leaq    (%r10,%rsi,8), %r10         # row_k_ptr += n*8
    jmp     .L_k_loop

.L_k_loop_end:
    /* Scale row i by alpha (vector part) */
    xorq    %rbx, %rbx
    jmp     .L_scale_vec_cond
.L_scale_vec:
    vmovupd (%r8,%rbx,8), %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rbx,8)
    addq    $4, %rbx
.L_scale_vec_cond:
    cmpq    %r12, %rbx
    jl      .L_scale_vec

    /* Scalar tail for scaling */
    cmpq    %rsi, %rbx
    jge     .L_i_loop_next
.L_scale_scalar:
    movsd   (%r8,%rbx,8), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   %xmm5, (%r8,%rbx,8)
    incq    %rbx
    cmpq    %rsi, %rbx
    jl      .L_scale_scalar

.L_i_loop_next:
    incq    %r9                         # i++
    leaq    (%r8,%rsi,8), %r8           # row_i_ptr += n*8
    jmp     .L_i_loop

.L_i_loop_end:
    /* Epilogue */
    vzeroupper
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
