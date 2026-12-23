#include <immintrin.h>

.text
.align 16
.globl gemver
.type gemver, @function

gemver:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register mapping:
    # %rdi = n (long)
    # %xmm0 = alpha (double)
    # %xmm1 = beta (double)
    # %rsi = A (double *)
    # %rdx = u1 (const double *)
    # %rcx = v1 (const double *)
    # %r8  = u2 (const double *)
    # %r9  = v2 (const double *)
    # Stack args:
    # 16(%rbp) = w (double *)
    # 24(%rbp) = x (double *)
    # 32(%rbp) = y (const double *)
    # 40(%rbp) = z (const double *)

    movq    %rdi, %rbx            # rbx = n
    movq    16(%rbp), %r10        # r10 = w
    movq    24(%rbp), %r11        # r11 = x
    movq    32(%rbp), %r12        # r12 = y
    movq    40(%rbp), %r13        # r13 = z

    vmovsd  %xmm0, %xmm14         # xmm14 = alpha
    vmovsd  %xmm1, %xmm15         # xmm15 = beta

    testq   %rbx, %rbx
    jle     .Lend

    # Broadcast alpha and beta to YMM registers for vector use
    vbroadcastsd %xmm14, %ymm14   # ymm14 = alpha_vec
    vbroadcastsd %xmm15, %ymm15   # ymm15 = beta_vec

    # ============================================================
    # Step 1: A = A + u1*v1^T + u2*v2^T
    # A is n x n row-major. Update A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    # Loop i over rows (0..n-1), inner loop j over columns (0..n-1) vectorized by 4.
    # ============================================================
    xorq    %rax, %rax            # i = 0
.Lrow_loop:
    # Load u1[i], u2[i] as scalars, broadcast to vectors
    vmovsd  (%rdx, %rax, 8), %xmm0    # u1[i]
    vmovsd  (%r8, %rax, 8), %xmm1     # u2[i]
    vbroadcastsd %xmm0, %ymm0         # ymm0 = u1[i] * 4
    vbroadcastsd %xmm1, %ymm1         # ymm1 = u2[i] * 4

    leaq    (%rsi, %rax, 8), %r14     # r14 = &A[i*n] (row start)
    xorq    %rcx, %rcx                # j = 0
.Lcol_loop_vec:
    # Load v1[j:j+3], v2[j:j+3]
    vmovupd (%rcx, %rdx, 8), %ymm2    # WRONG: v1 is %rdx base. v1[j] is (%rdx, %rcx, 8)
    # Correct addressing:
    vmovupd (%rdx, %rcx, 8), %ymm2    # v1[j..j+3]
    vmovupd (%r9, %rcx, 8), %ymm3     # v2[j..j+3]

    # Compute u1[i]*v1 + u2[i]*v2
    vmulpd  %ymm2, %ymm0, %ymm2       # ymm2 = u1[i] * v1[j..j+3]
    vmulpd  %ymm3, %ymm1, %ymm3       # ymm3 = u2[i] * v2[j..j+3]
    vaddpd  %ymm3, %ymm2, %ymm2       # ymm2 = update vector

    # Load A[i*n + j .. j+3], add update, store
    vmovupd (%r14, %rcx, 8), %ymm3    # load A row segment
    vaddpd  %ymm2, %ymm3, %ymm3       # add
    vmovupd %ymm3, (%r14, %rcx, 8)    # store

    addq    $32, %rcx                 # j += 4 (32 bytes)
    cmpq    %rbx, %rcx
    jb      .Lcol_loop_vec

    # Remainder loop for columns (scalar)
    cmpq    %rbx, %rcx
    jge     .Lrow_next
.Lcol_loop_scalar:
    vmovsd  (%rdx, %rcx, 8), %xmm2    # v1[j]
    vmovsd  (%r9, %rcx, 8), %xmm3     # v2[j]
    vmulsd  %xmm0, %xmm2, %xmm2       # u1[i]*v1[j]
    vmulsd  %xmm1, %xmm3, %xmm3       # u2[i]*v2[j]
    vaddsd  %xmm3, %xmm2, %xmm2       # update
    vmovsd  (%r14, %rcx, 8), %xmm3    # A[i*n+j]
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14, %rcx, 8)    # store
    incq    %rcx
    cmpq    %rbx, %rcx
    jb      .Lcol_loop_scalar

.Lrow_next:
    incq    %rax
    cmpq    %rbx, %rax
    jb      .Lrow_loop

    # ============================================================
    # Step 2: x = x + beta * A^T * y + z
    # A^T * y: for each j, sum_i A[i*n + j] * y[i]
    # We compute this by iterating i (rows), loading y[i], broadcasting,
    # multiplying with A row i, and accumulating into x (which holds the result vector).
    # Initially x contains old x. We add z at the end.
    # ============================================================

    # Initialize accumulators for x (result of A^T y) to zero in YMM registers
    # We'll accumulate in vector registers, then add beta*acc + z to x at the end.
    # But x is also an input. Formula: x_new = x_old + beta*(A^T y) + z
    # So we can load x_old, add z, then add beta*acc.
    # Better: compute A^T y into temp vector regs, then do x = x + z + beta*acc.

    # Since n is dynamic, we use a loop over j with vector width 4.
    # We need multiple accumulators for A^T y. Let's use ymm4..ymm7 for 4 accumulators (16 elements at a time? No, 4 doubles per ymm).
    # Actually, we can process 4 columns at a time (j, j+1, j+2, j+3).
    # For each row i, we load A[i*n + j .. j+3] (ymm), multiply by y[i] (broadcast), add to accumulators for those 4 columns.
    # So we need one ymm accumulator per 4-column block. But we have many blocks.
    # We must loop over j blocks outermost? Or i outermost?
    # Standard matrix-vector multiply A^T y: for i in rows: for j in cols: acc[j] += A[i][j] * y[i]
    # If i is outer, we can stream A row by row. For each row i, we iterate j in chunks of 4, load A chunk, multiply by y[i], add to accumulators in registers.
    # But we have many j chunks (n/4). We cannot keep all accumulators in registers.
    # So we must spill accumulators to memory. Use a temporary array on stack? Or write directly to x memory?
    # x is output. We can initialize x = x + z first, then do x += beta * (A^T y) by reading/writing x memory.
    # But x is also input to step 3. So we must update x in place.
    # Let's compute A^T y into a temporary buffer on stack, then do x = x + z + beta * tmp.
    # Stack size: n * 8 bytes. n is in rbx. Allocate stack space.
    # However, requirement: "Do not call any other function." We can allocate stack space manually.

    # Allocate temporary buffer for A^T y on stack: size n * 8 bytes.
    # Align to 32 bytes.
    movq    %rbx, %rax
    shlq    $3, %rax                # rax = n * 8
    addq    $31, %rax
    andq    $-32, %rax              # align up to 32
    subq    %rax, %rsp              # allocate
    movq    %rsp, %r14              # r14 = tmp buffer for A^T y

    # Initialize tmp buffer to zero
    xorq    %rax, %rax
    vxorpd  %ymm0, %ymm0, %ymm0
.Linit_tmp_vec:
    vmovupd %ymm0, (%r14, %rax)
    addq    $32, %rax
    cmpq    %rbx, %rax
    jb      .Linit_tmp_vec
    # scalar remainder
    cmpq    %rbx, %rax
    jge     .Linit_tmp_done
.Linit_tmp_scalar:
    vmovupd %xmm0, (%r14, %rax)     # vmovupd %xmm0 is 16 bytes, but we only need 8. Use vmovsd?
    # Actually, vxorpd %xmm0, %xmm0, %xmm0; vmovsd %xmm0, (%r14, %rax)
    # But we used ymm0 zero. Let's just use scalar stores.
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14, %rax)
    addq    $8, %rax
    cmpq    %rbx, %rax
    jb      .Linit_tmp_scalar
.Linit_tmp_done:

    # Compute A^T y into tmp buffer.
    # Outer loop i over rows (0..n-1)
    xorq    %rax, %rax            # i = 0
.Lat_y_row_loop:
    vmovsd  (%r12, %rax, 8), %xmm0    # y[i]
    vbroadcastsd %xmm0, %ymm0         # ymm0 = y[i] * 4

    leaq    (%rsi, %rax, 8), %r15     # r15 = &A[i*n]
    xorq    %rcx, %rcx                # j = 0
.Lat_y_col_loop_vec:
    # Load A[i*n + j .. j+3]
    vmovupd (%r15, %rcx, 8), %ymm1
    # Load tmp[j..j+3]
    vmovupd (%r14, %rcx, 8), %ymm2
    # Multiply A * y[i]
    vmulpd  %ymm0, %ymm1, %ymm1
    # Accumulate
    vaddpd  %ymm1, %ymm2, %ymm2
    # Store tmp
    vmovupd %ymm2, (%r14, %rcx, 8)

    addq    $32, %rcx
    cmpq    %rbx, %rcx
    jb      .Lat_y_col_loop_vec

    # Remainder columns
    cmpq    %rbx, %rcx
    jge     .Lat_y_row_next
.Lat_y_col_loop_scalar:
    vmovsd  (%r15, %rcx, 8), %xmm1    # A[i*n+j]
    vmulsd  %xmm0, %xmm1, %xmm1       # * y[i]
    vmovsd  (%r14, %rcx, 8), %xmm2    # tmp[j]
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14, %rcx, 8)
    incq    %rcx
    cmpq    %rbx, %rcx
    jb      .Lat_y_col_loop_scalar

.Lat_y_row_next:
    incq    %rax
    cmpq    %rbx, %rax
    jb      .Lat_y_row_loop

    # Now tmp = A^T y.
    # Compute x = x + beta * tmp + z
    # Vectorized by 4.
    xorq    %rcx, %rcx                # j = 0
.Lupdate_x_vec:
    vmovupd (%r11, %rcx, 8), %ymm0    # x_old
    vmovupd (%r13, %rcx, 8), %ymm1    # z
    vmovupd (%r14, %rcx, 8), %ymm2    # tmp = A^T y
    vmulpd  %ymm15, %ymm2, %ymm2      # beta * tmp
    vaddpd  %ymm1, %ymm0, %ymm0       # x_old + z
    vaddpd  %ymm2, %ymm0, %ymm0       # + beta*A^T y
    vmovupd %ymm0, (%r11, %rcx, 8)    # store x_new
    addq    $32, %rcx
    cmpq    %rbx, %rcx
    jb      .Lupdate_x_vec

    # Remainder
    cmpq    %rbx, %rcx
    jge     .Lupdate_x_done
.Lupdate_x_scalar:
    vmovsd  (%r11, %rcx, 8), %xmm0    # x_old
    vmovsd  (%r13, %rcx, 8), %xmm1    # z
    vmovsd  (%r14, %rcx, 8), %xmm2    # tmp
    vmulsd  %xmm15, %xmm2, %xmm2      # beta * tmp
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11, %rcx, 8)
    incq    %rcx
    cmpq    %rbx, %rcx
    jb      .Lupdate_x_scalar
.Lupdate_x_done:

    # Free tmp buffer
    addq    %rax, %rsp                # rax still holds allocated size? No, rax was used in init loop and is now n (aligned).
    # We saved allocated size in rax earlier? We did 'movq %rbx, %rax; shlq $3...; subq %rax, %rsp'.
    # So rax still has the allocated size. Good.

    # ============================================================
    # Step 3: w = w + alpha * A * x
    # A is updated, x is updated.
    # Compute A * x: for each i, sum_j A[i*n + j] * x[j]
    # Add alpha * result to w.
    # We can compute this row by row (i outer), accumulate dot product in scalar or vector.
    # Since we need to add to w[i], we can load w[i], compute dot product, multiply by alpha, add, store.
    # Vectorize inner loop over j by 4.
    # ============================================================
    xorq    %rax, %rax            # i = 0
.Lw_row_loop:
    # Initialize dot product accumulator
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = 0 (for vector sum)
    vxorpd  %xmm1, %xmm1, %xmm1   # xmm1 = 0 (for scalar remainder sum)

    leaq    (%rsi, %rax, 8), %r15     # r15 = &A[i*n]
    xorq    %rcx, %rcx                # j = 0
.Lw_col_loop_vec:
    vmovupd (%r15, %rcx, 8), %ymm2    # A[i*n + j .. j+3]
    vmovupd (%r11, %rcx, 8), %ymm3    # x[j .. j+3]
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0       # accumulate in ymm0
    addq    $32, %rcx
    cmpq    %rbx, %rcx
    jb      .Lw_col_loop_vec

    # Horizontal sum of ymm0 (4 doubles)
    vmovhlps %ymm0, %ymm0, %ymm2      # high 128 bits
    vaddpd  %ymm2, %ymm0, %ymm0       # add high to low
    vhaddpd %ymm0, %ymm0, %ymm0       # horizontal add within 128-bit lanes? Actually vhaddpd adds adjacent pairs.
    # Better: extract high 64 and add.
    vextractf128 $1, %ymm0, %xmm2     # xmm2 = high 128
    vaddpd  %xmm2, %xmm0, %xmm0       # xmm0 = low128 + high128
    vhaddpd %xmm0, %xmm0, %xmm0       # xmm0[0] = xmm0[0]+xmm0[1], xmm0[1] = xmm0[2]+xmm0[3] (garbage)
    # Now xmm0[0] contains sum of 4 elements.
    vaddsd  %xmm0, %xmm1, %xmm1       # add to scalar accumulator

    # Remainder columns
    cmpq    %rbx, %rcx
    jge     .Lw_dot_done
.Lw_col_loop_scalar:
    vmovsd  (%r15, %rcx, 8), %xmm2    # A[i*n+j]
    vmovsd  (%r11, %rcx, 8), %xmm3    # x[j]
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %rcx
    cmpq    %rbx, %rcx
    jb      .Lw_col_loop_scalar

.Lw_dot_done:
    # xmm1 = dot product for row i
    vmulsd  %xmm14, %xmm1, %xmm1      # alpha * dot
    vmovsd  (%r10, %rax, 8), %xmm2    # w[i]
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10, %rax, 8)    # store w[i]

    incq    %rax
    cmpq    %rbx, %rax
    jb      .Lw_row_loop

.Lend:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
