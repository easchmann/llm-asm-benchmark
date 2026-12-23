.section .text
.global mvt
.type mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
mvt:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignment (callee-saved for loop-invariant bases)
    movq    %rdi, %rbx          # RBX = n
    movq    %rsi, %r12          # R12 = x1 base
    movq    %rdx, %r13          # R13 = x2 base
    movq    %rcx, %r14          # R14 = y_1 base
    movq    %r8,  %r15          # R15 = y_2 base
    movq    %r9,  %rbp          # RBP = A base

    # Precompute row_stride = n * 8 (bytes between rows)
    leaq    (,%rbx,8), %r10     # R10 = row_stride

    # Precompute vector_limit = n & ~3 (largest multiple of 4 <= n)
    movq    %rbx, %r11
    andq    $~3, %r11           # R11 = vector_limit

    # ============================================================
    # First kernel: x1[i] += sum_j A[i][j] * y_1[j]   (row-wise)
    # Outer loop over i (rows)
    # RSI = row index i
    # RDI = pointer to current row of A
    # ============================================================
    xorq    %rsi, %rsi          # i = 0
    movq    %rbp, %rdi          # row_ptr = A

.L_outer_x1:
    # Initialize accumulator YMM0 to zero
    vxorpd  %ymm0, %ymm0, %ymm0

    # Inner vector loop over j (4 doubles per iteration) - with pre-check
    xorq    %rcx, %rcx          # j = 0
    jmp     .L_vec_x1_check
.L_vec_x1:
    vmovupd (%r14,%rcx,8), %ymm1        # load y_1[j..j+3]
    vmovupd (%rdi,%rcx,8), %ymm2        # load A[i][j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1         # y_1 * A
    vaddpd  %ymm1, %ymm0, %ymm0         # accumulate
    addq    $4, %rcx
.L_vec_x1_check:
    cmpq    %r11, %rcx
    jl      .L_vec_x1

    # Horizontal sum of YMM0 -> XMM0 (scalar sum)
    vextractf128 $1, %ymm0, %xmm1       # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0         # add low + high
    vhaddpd %xmm0, %xmm0, %xmm0         # hadd: xmm0[0] = total sum

    # Scalar remainder loop (j = vector_limit .. n-1)
.L_scalar_x1:
    cmpq    %rbx, %rcx
    jge     .L_done_scalar_x1
    movsd   (%r14,%rcx,8), %xmm1        # y_1[j]
    mulsd   (%rdi,%rcx,8), %xmm1        # * A[i][j]
    addsd   %xmm1, %xmm0                # accumulate
    incq    %rcx
    jmp     .L_scalar_x1

.L_done_scalar_x1:
    # Update x1[i] += accumulated sum
    addsd   (%r12,%rsi,8), %xmm0
    movsd   %xmm0, (%r12,%rsi,8)

    # Next row
    incq    %rsi
    addq    %r10, %rdi                  # row_ptr += row_stride
    cmpq    %rbx, %rsi
    jne     .L_outer_x1

    # ============================================================
    # Second kernel: x2[i] += sum_j A[j][i] * y_2[j]   (column-wise)
    # Implemented as rank-1 updates: for each j, x2[:] += y_2[j] * A[j][:]
    # Outer loop over j (rows of A, columns of A^T)
    # RSI = column index j
    # RDI = pointer to current row of A (A[j][:])
    # ============================================================
    xorq    %rsi, %rsi          # j = 0
    movq    %rbp, %rdi          # row_ptr = A

.L_outer_x2:
    # Broadcast y_2[j] to all lanes of YMM3
    vbroadcastsd (%r15,%rsi,8), %ymm3

    # Inner vector loop over i (4 doubles per iteration) - with pre-check
    xorq    %rcx, %rcx          # i = 0
    jmp     .L_vec_x2_check
.L_vec_x2:
    vmovupd (%rdi,%rcx,8), %ymm0        # load A[j][i..i+3]
    vmulpd  %ymm3, %ymm0, %ymm0         # * y_2[j]
    vaddpd  (%r13,%rcx,8), %ymm0, %ymm0 # + x2[i..i+3]
    vmovupd %ymm0, (%r13,%rcx,8)        # store back
    addq    $4, %rcx
.L_vec_x2_check:
    cmpq    %r11, %rcx
    jl      .L_vec_x2

    # Scalar remainder loop (i = vector_limit .. n-1)
.L_scalar_x2:
    cmpq    %rbx, %rcx
    jge     .L_done_scalar_x2
    movsd   (%rdi,%rcx,8), %xmm0        # A[j][i]
    mulsd   (%r15,%rsi,8), %xmm0        # * y_2[j]
    addsd   (%r13,%rcx,8), %xmm0        # + x2[i]
    movsd   %xmm0, (%r13,%rcx,8)        # store back
    incq    %rcx
    jmp     .L_scalar_x2

.L_done_scalar_x2:
    # Next column / row of A
    incq    %rsi
    addq    %r10, %rdi                  # row_ptr += row_stride
    cmpq    %rbx, %rsi
    jne     .L_outer_x2

    # Epilogue
    vzeroupper                          # avoid SSE/AVX transition penalty
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mvt, .-mvt
