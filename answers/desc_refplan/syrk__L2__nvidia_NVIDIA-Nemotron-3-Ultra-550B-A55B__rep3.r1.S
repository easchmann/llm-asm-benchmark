/*  SYRK  –  symmetric rank‑k update
 *  C = alpha * A * A^T + beta * C   (lower triangle of C only)
 *
 *  void syrk(long n, long m, double alpha, double beta,
 *            double *C, const double *A);
 *
 *  System V AMD64 ABI:
 *    rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *  Only rbx is callee‑saved; it holds m rounded down to a multiple of 4.
 *  Uses AVX (256‑bit) for vector dot product, SSE2 movsd for scalar loads/stores
 *  to avoid assembler operand‑type issues with VEX‑encoded vmovsd memory forms.
 */

.text
.globl  syrk
.type   syrk, @function
syrk:
    pushq   %rbx                    # save callee‑saved register

    /* rbx = m_vec = m & -4  (largest multiple of 4 ≤ m) */
    movq    %rsi, %rbx
    andq    $-4, %rbx

    /* r9 = current row of C (starts at C, advances by 8*n each outer iteration) */
    movq    %rdx, %r9               # r9 = C
    /* r8 = current row of A (row i, advances by 8*m each outer iteration) */
    movq    %rcx, %r8               # r8 = A
    /* rdx will be reused as the row index i */
    xorq    %rdx, %rdx              # i = 0

.outer_loop:
    cmpq    %rdi, %rdx              # i < n ?
    jge     .outer_done

    /* r10 = row j of A (starts at A for each i, advances by 8*m) */
    movq    %rcx, %r10
    /* r11 = column index j */
    xorq    %r11, %r11              # j = 0

.inner_loop:
    cmpq    %rdx, %r11              # j ≤ i ?
    jg      .inner_done

    /* ---- dot product of row i (r8) and row j (r10) ---- */
    vxorpd  %ymm2, %ymm2, %ymm2     # vector accumulator = 0
    xorq    %rax, %rax              # k = 0

.vec_loop:
    cmpq    %rbx, %rax              # k < m_vec ?
    jge     .vec_done
    vmovupd (%r8,%rax,8), %ymm3     # load 4 doubles from A[i]
    vmovupd (%r10,%rax,8), %ymm4    # load 4 doubles from A[j]
    vmulpd  %ymm4, %ymm3, %ymm3     # element‑wise multiply
    vaddpd  %ymm3, %ymm2, %ymm2     # accumulate
    addq    $4, %rax                # k += 4
    jmp     .vec_loop

.vec_done:
    /* reduce ymm2 (4 lanes) to a scalar in xmm3 */
    vextractf128 $1, %ymm2, %xmm4   # high 128 bits
    vaddpd  %xmm4, %xmm2, %xmm2     # add low + high
    vhaddpd %xmm2, %xmm2, %xmm2     # horizontal add
    vhaddpd %xmm2, %xmm2, %xmm2     # horizontal add again
    vmovsd  %xmm2, %xmm3            # dot product in xmm3

    /* scalar tail for remaining k (m_vec ≤ k < m) */
.scalar_loop:
    cmpq    %rsi, %rax              # k < m ?
    jge     .scalar_done
    movsd   (%r8,%rax,8), %xmm4     # load A[i][k]
    movsd   (%r10,%rax,8), %xmm5    # load A[j][k]
    vmulsd  %xmm5, %xmm4, %xmm4     # multiply
    vaddsd  %xmm4, %xmm3, %xmm3     # accumulate
    incq    %rax
    jmp     .scalar_loop

.scalar_done:
    /* ---- C[i][j] = beta * C[i][j] + alpha * dot ---- */
    movsd   (%r9,%r11,8), %xmm4     # load C[i][j]
    vmulsd  %xmm1, %xmm4, %xmm4     # beta * C[i][j]
    vmulsd  %xmm0, %xmm3, %xmm3     # alpha * dot
    vaddsd  %xmm3, %xmm4, %xmm4     # sum
    movsd   %xmm4, (%r9,%r11,8)     # store back

    /* next j */
    incq    %r11
    leaq    (%r10,%rsi,8), %r10     # r10 += 8*m
    jmp     .inner_loop

.inner_done:
    /* next i */
    leaq    (%r8,%rsi,8), %r8       # r8 += 8*m
    leaq    (%r9,%rdi,8), %r9       # r9 += 8*n
    incq    %rdx
    jmp     .outer_loop

.outer_done:
    popq    %rbx
    vzeroupper
    ret

.size   syrk, .-syrk
