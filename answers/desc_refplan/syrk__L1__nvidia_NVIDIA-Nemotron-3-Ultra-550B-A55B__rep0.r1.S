/*  SYRK: symmetric rank-k update
 *  C := beta*C + alpha*A*A^T  (lower triangle only)
 *  void syrk(long n, long m, double alpha, double beta,
 *            double *C, const double *A)
 *
 *  System V AMD64 ABI:
 *    rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta,
 *    rdx = C, rcx = A
 */

.section .text
.globl syrk
.type syrk, @function
syrk:
    .cfi_startproc
    pushq   %rbx                    # save callee-saved rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16

    # rbx = m rounded down to multiple of 4 (vector loop limit)
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # r9 = current row of C (starts at C, advances by 8*n each i)
    movq    %rdx, %r9
    # r8 = current row of A for i (starts at A, advances by 8*m each i)
    movq    %rcx, %r8
    # rdx = row index i
    xorq    %rdx, %rdx

    # xmm0 = alpha, xmm1 = beta (already in place)

.outer_loop:
    # inner loop over j = 0 .. i
    movq    %rcx, %r10              # row_j_A starts at A
    xorq    %r11, %r11              # j = 0

.inner_loop:
    # --- dot product of row_i_A (r8) and row_j_A (r10) ---
    vxorpd  %ymm2, %ymm2, %ymm2     # vector accumulator = 0
    xorq    %rax, %rax              # k = 0

.vector_loop:
    cmpq    %rbx, %rax
    jge     .vector_done
    vmovupd (%r8,%rax,8), %ymm3     # load 4 doubles from A[i]
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3  # multiply by A[j]
    vaddpd  %ymm3, %ymm2, %ymm2     # accumulate
    addq    $4, %rax
    jmp     .vector_loop

.vector_done:
    # horizontal sum of ymm2 -> xmm2 (scalar dot product)
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vmovhlps %xmm2, %xmm2, %xmm3    # xmm3[63:0] = xmm2[127:64]
    vaddsd  %xmm3, %xmm2, %xmm2

    # scalar tail for k = rbx .. m-1
.scalar_loop:
    cmpq    %rsi, %rax
    jge     .scalar_done
    movsd   (%r8,%rax,8), %xmm3
    mulsd   (%r10,%rax,8), %xmm3
    addsd   %xmm3, %xmm2
    incq    %rax
    jmp     .scalar_loop

.scalar_done:
    # --- update C[i][j] = beta*C[i][j] + alpha*dot ---
    movsd   (%r9,%r11,8), %xmm3     # load C[i][j]
    mulsd   %xmm1, %xmm3            # beta * C[i][j]
    mulsd   %xmm0, %xmm2            # alpha * dot
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r9,%r11,8)     # store back

    # next j
    incq    %r11
    leaq    (%r10,%rsi,8), %r10     # row_j_A += 8*m
    cmpq    %rdx, %r11
    jle     .inner_loop

    # next i
    incq    %rdx
    leaq    (%r9,%rdi,8), %r9       # C row += 8*n
    leaq    (%r8,%rsi,8), %r8       # row_i_A += 8*m
    cmpq    %rdi, %rdx
    jl      .outer_loop

    popq    %rbx
    .cfi_def_cfa_offset 8
    vzeroupper
    ret
    .cfi_endproc
.size syrk, .-syrk
