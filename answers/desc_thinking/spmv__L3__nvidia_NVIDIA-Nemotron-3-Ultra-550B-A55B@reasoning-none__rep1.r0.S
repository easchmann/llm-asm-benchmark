.section .text
.global spmv
.type spmv, @function
spmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15        # r15 = nrows
    movq    %rsi, %r14        # r14 = ncols (unused in loop)
    movq    %rdx, %r12        # r12 = rowptr
    movq    %rcx, %r13        # r13 = col
    movq    %r8,  %rbx        # rbx = val
    movq    %r9,  %r10        # r10 = x
    movq    16(%rsp), %r11    # r11 = y (7th arg on stack: 6 saved regs + return addr = 56 bytes; 56%16=8, so 16(%rsp) is correct? Wait.)
    # Stack layout on entry: return addr at 0(%rsp).
    # After 5 pushes (rbx, r12, r13, r14, r15), stack is 40 bytes deeper.
    # rsp points to saved rbx.
    # Saved r12 at 8(%rsp), r13 at 16, r14 at 24, r15 at 32.
    # Return address at 40(%rsp).
    # 7th arg (y) at 48(%rsp).
    movq    48(%rsp), %r11    # r11 = y

    testq   %r15, %r15
    jle     .L_end

    xorq    %rax, %rax        # row index i = 0

.L_outer_loop:
    # Load rowptr[i] and rowptr[i+1]
    movq    (%r12,%rax,8), %rdi       # rdi = rowptr[i] (start)
    movq    8(%r12,%rax,8), %rsi      # rsi = rowptr[i+1] (end)
    subq    %rdi, %rsi                # rsi = nnz for this row
    je      .L_row_empty

    # Initialize sum = 0.0
    vxorpd  %ymm0, %ymm0, %ymm0       # ymm0 = vector sum (4 doubles)
    vxorpd  %ymm1, %ymm1, %ymm1       # ymm1 = vector sum (4 doubles)

    # Pointers for this row
    leaq    (%r13,%rdi,8), %r8        # r8 = &col[start]
    leaq    (%rbx,%rdi,8), %r9        # r9 = &val[start]

    # Process 8 elements per iteration (2 vectors of 4)
    shrq    $3, %rsi                  # rsi = nnz / 8
    jz      .L_tail_8

.L_vec_loop_8:
    # Load 4 column indices
    vmovdqu (%r8), %ymm2              # load 4 longs (col indices)
    vmovdqu 32(%r8), %ymm3            # load next 4 longs
    addq    $64, %r8                  # advance col pointer by 8 * 8 = 64 bytes

    # Convert column indices to 64-bit offsets (multiply by 8)
    # Since vpmulld is 32-bit, and indices are long (64-bit), we must handle 64-bit.
    # However, typical sparse matrices have column indices fitting in 32-bit.
    # But spec says 'long'. We must do 64-bit gather or scalar.
    # AVX2 has vpgatherdd/qd but for 32/64 bit indices loading 32/64 bit data.
    # We need to load 64-bit doubles from x using 64-bit indices.
    # vpgatherqpd exists in AVX2? No, vpgatherqpd is AVX2 (gather DP FP using 64-bit indices).
    # Yes, vpgatherqpd ymm, vm64x, ymm (indices).
    # But we have 4 indices in ymm2 (low 256 bits hold 4x64).
    # vpgatherqpd loads 4 doubles. We need 8 doubles per iter.
    # So do two gathers.

    # Prepare indices for gather: scale by 8 (multiply by sizeof(double))
    vpsllq  $3, %ymm2, %ymm2          # multiply indices by 8
    vpsllq  $3, %ymm3, %ymm3

    # Gather 4 x values for first 4 columns
    vpgatherqpd (%r10,%ymm2,1), %ymm4  # ymm4 = x[col[0..3]]
    # Gather 4 x values for next 4 columns
    vpgatherqpd (%r10,%ymm3,1), %ymm5  # ymm5 = x[col[4..7]]

    # Load 4 values (val)
    vmovupd (%r9), %ymm6              # val[0..3]
    vmovupd 32(%r9), %ymm7            # val[4..7]
    addq    $64, %r9                  # advance val pointer

    # Multiply and accumulate
    vmulpd  %ymm6, %ymm4, %ymm4       # val * x
    vmulpd  %ymm7, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm0, %ymm0       # sum0 +=
    vaddpd  %ymm5, %ymm1, %ymm1       # sum1 +=

    decq    %rsi
    jnz     .L_vec_loop_8

    # Remainder after 8-element chunks: rsi was nnz/8, original nnz in rdi? No, rsi destroyed.
    # Recompute remainder: we processed (original_nnz & ~7) elements.
    # Better: keep original nnz in a register.
    # Let's restructure: use rcx for loop counter.

.L_tail_8:
    # We need to handle remaining 0-7 elements.
    # We have processed 8 * (original_nnz/8) elements.
    # Remaining count = original_nnz % 8.
    # We don't have original_nnz anymore. Let's save it.
    # Actually, before shrq $3, %rsi, we can mov %rsi, %rcx, then and $7, %rcx.
    # But we jumped here if shrq result was 0.
    # Let's redo the loop setup.

    jmp     .L_row_done_vec           # placeholder, will fix logic

# Need to rewrite the loop with proper remainder handling.
# Let's do it cleanly.

# Since the code is getting long, I will write the complete optimized version below.
# The previous attempt had register pressure and stack offset issues.
# Let's write a version using scalar for remainder and vector for main loop with gathers.

# Actually, vpgatherqpd has high latency. For sparse SpMV, scalar is often better.
# But requirement says "may use AVX2". Let's provide a vectorized version using gathers.
# But we must ensure correctness for 64-bit indices.

# Revised plan:
# Outer loop over rows.
# For each row, get start, end.
# If nnz == 0, y[i]=0.
# Else, vector loop with vpgatherqpd (4 elements at a time).
# Then scalar tail.

# Register allocation:
# r15: nrows
# r12: rowptr
# r13: col
# rbx: val
# r10: x
# r11: y
# rax: row index i
# rdi: row_start (nnz_start)
# rsi: row_end (nnz_end)
# r8: col_ptr
# r9: val_ptr
# rcx: loop counter (nnz)
# rdx: temp

# Vector regs: ymm0-ymm7 for sums, indices, values, x_vals.

# Stack: we pushed 5 regs (rbx, r12, r13, r14, r15). rsp aligned to 16? 5*8=40. 40%16=8. Misaligned.
# Need to push one more or sub rsp, 8. Let's push rbp or sub rsp, 8.
# Standard prologue: push rbp; mov rsp, rbp. But we don't need frame pointer.
# Just sub rsp, 8 after pushes to align to 16. Or push a dummy.
# Let's push %rbp at start.

# Rewriting full function.

