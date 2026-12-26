/* trmm.S - x86-64 AVX2 implementation of
 *   void trmm(long m, long n, double alpha,
 *             const double *A, double *B)
 * Computes B := alpha * A^T * B where A is m×m unit lower triangular,
 * B is m×n, both row-major. */

.section .text
.align 16
.globl trmm
.type trmm, @function

trmm:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers
     * ---------------------------------------------------------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ------------------------------------------------------------
     * Register assignment (System V AMD64 ABI)
     *   RDI = m, RSI = n, XMM0 = alpha, RDX = A, RCX = B
     * Callee-saved:
     *   RBX = n_stride (n*8)
     *   RBP = m_stride (m*8)
     *   R12 = m
     *   R13 = n
     *   R14 = A (base)
     *   R15 = B (base)
     * Caller-saved temporaries:
     *   R8  = i (outer loop index)
     *   R9  = k (inner loop index)
     *   R10 = col (column chunk index, in elements)
     *   R11 = pointer to current row B[i]
     *   RDI = i8 = i*8 (reused after saving m)
     *   RSI = chunk_offset = col*8 (reused after saving n)
     *   RDX, RCX = address temporaries for inner loop pointers
     * Vector registers:
     *   XMM0 = alpha (preserved throughout)
     *   YMM0 = accumulator for 4-column chunk
     *   YMM1 = broadcast A[k][i] / alpha
     *   YMM2 = loaded chunk of B[k]
     *   XMM1..XMM3 = scalar temporaries
     * ---------------------------------------------------------- */
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    leaq    (,%r13,8), %rbx     # n_stride = n * 8 (bytes)
    leaq    (,%r12,8), %rbp     # m_stride = m * 8 (bytes)

    xorq    %r8, %r8            # i = 0

/* ============================================================
 * Outer loop over rows i = 0 .. m-1
 * =========================================================== */
.align 16
outer_loop:
    /* Address of B[i] row: B + i * n_stride */
    movq    %r8, %r11
    imulq   %rbx, %r11
    addq    %r15, %r11          # R11 = B + i * n_stride

    /* i8 = i * 8 (byte offset for A column) */
    leaq    (,%r8,8), %rdi      # RDI = i * 8

    xorq    %r10, %r10          # col = 0

/* ------------------------------------------------------------
 * Vectorised column loop: process 4 doubles per iteration
 * ---------------------------------------------------------- */
.align 16
vector_loop:
    /* Check if at least 4 columns remain: col+4 <= n */
    leaq    4(%r10), %rdx
    cmpq    %r13, %rdx
    ja      scalar_loop         # jump to remainder handling

    /* chunk_offset = col * 8 */
    leaq    (,%r10,8), %rsi     # RSI = col * 8

    /* Load B[i][col:col+4] into YMM0 */
    vmovupd (%r11,%rsi), %ymm0

    /* Inner loop over k = i+1 .. m-1 */
    leaq    1(%r8), %r9         # k = i+1

    /* Compute initial pointers for k = i+1:
     * A_k = A + k * m_stride + i8
     * B_k = B + k * n_stride + chunk_offset
     */
    movq    %r9, %rdx
    imulq   %rbp, %rdx          # rdx = k * m_stride
    addq    %r14, %rdx          # rdx = A + k * m_stride
    addq    %rdi, %rdx          # rdx = A[k][i] address

    movq    %r9, %rcx
    imulq   %rbx, %rcx          # rcx = k * n_stride
    addq    %r15, %rcx          # rcx = B + k * n_stride
    addq    %rsi, %rcx          # rcx = B[k] chunk address

.align 16
inner_k_loop:
    vmovsd  (%rdx), %xmm1       # load A[k][i] (scalar)
    vbroadcastsd %xmm1, %ymm1   # broadcast to 4 lanes

    vmovupd (%rcx), %ymm2       # load B[k] chunk

    /* Multiply-add: YMM0 += YMM1 * YMM2 (using separate mul/add to avoid FMA) */
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    %rbp, %rdx          # next A row (add m_stride)
    addq    %rbx, %rcx          # next B row (add n_stride)

    incq    %r9
    cmpq    %r12, %r9
    jl      inner_k_loop

    /* Scale accumulated chunk by alpha */
    vbroadcastsd %xmm0, %ymm1   # broadcast alpha
    vmulpd  %ymm1, %ymm0, %ymm0

    /* Store result back to B[i][col:col+4] */
    vmovupd %ymm0, (%r11,%rsi)

    /* Next 4-column chunk */
    addq    $4, %r10
    jmp     vector_loop

/* ------------------------------------------------------------
 * Scalar remainder loop: handles 1–3 remaining columns
 * ---------------------------------------------------------- */
.align 16
scalar_loop:
    cmpq    %r13, %r10
    jge     next_i              # no remainder columns

    /* Address of B[i][col] */
    leaq    (%r11,%r10,8), %rdx
    movsd   (%rdx), %xmm1       # load B[i][col]

    /* Inner loop over k = i+1 .. m-1 */
    leaq    1(%r8), %r9         # k = i+1

    /* Compute initial pointers for k = i+1:
     * A_k = A + k * m_stride + i8
     * B_k = B + k * n_stride + col*8
     */
    movq    %r9, %rsi
    imulq   %rbp, %rsi          # rsi = k * m_stride
    addq    %r14, %rsi          # rsi = A + k * m_stride
    addq    %rdi, %rsi          # rsi = A[k][i] address

    movq    %r9, %rcx
    imulq   %rbx, %rcx          # rcx = k * n_stride
    addq    %r15, %rcx          # rcx = B + k * n_stride
    leaq    (%rcx,%r10,8), %rcx # rcx = B[k][col] address

.align 16
inner_k_scalar:
    movsd   (%rsi), %xmm2       # A[k][i]
    movsd   (%rcx), %xmm3       # B[k][col]

    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    addq    %rbp, %rsi          # next A row
    addq    %rbx, %rcx          # next B row

    incq    %r9
    cmpq    %r12, %r9
    jl      inner_k_scalar

    /* Scale by alpha */
    mulsd   %xmm0, %xmm1

    /* Store back */
    movsd   %xmm1, (%rdx)

    incq    %r10
    jmp     scalar_loop

/* ------------------------------------------------------------
 * Advance outer loop
 * ---------------------------------------------------------- */
next_i:
    incq    %r8
    cmpq    %r12, %r8
    jl      outer_loop

/* ------------------------------------------------------------
 * Epilogue
 * ---------------------------------------------------------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size trmm, .-trmm
