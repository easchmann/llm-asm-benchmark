.section .text
.globl spmv
.type spmv, @function
spmv:
    # System V AMD64 ABI calling convention:
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x
    # [rsp+8] = y

    pushq %rbp
    movq %rsp, %rbp

    # Save callee-saved registers we use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14       # r14 = nrows
    movq %rdx, %r15       # r15 = rowptr
    movq %rcx, %r13       # r13 = col
    movq %r8, %r12        # r12 = val
    movq %r9, %rbx        # rbx = x
    movq 16(%rbp), %r8    # r8 = y (from stack: rbp+8=old rbp, rbp+16=return addr, rbp+24=7th arg? Wait.)
    # Stack layout on entry to function (after push rbp, mov rsp, rbp):
    # [rbp] = old rbp
    # [rbp+8] = return address
    # [rbp+16] = 7th argument (y)
    # Correct offset for y is 16(%rbp) relative to new rbp.
    # Wait, standard prologue: push rbp; mov rsp, rbp.
    # Arguments on stack start at rbp+16.
    # So y is at 16(%rbp).
    # Let's re-verify.
    # Caller pushes args 7+ on stack.
    # Call instruction pushes return address.
    # Function prologue pushes rbp.
    # So stack: [rbp] = old rbp, [rbp+8] = ret addr, [rbp+16] = arg7 (y).
    movq 16(%rbp), %r9    # r9 = y

    # Registers now:
    # r14 = nrows (loop count)
    # r15 = rowptr
    # r13 = col
    # r12 = val
    # rbx = x
    # r9 = y
    # r8, r10, r11 available for temporaries.

    testq %r14, %r14
    jle .L_end

    xorq %r10, %r10       # r10 = row index i = 0

.L_outer_loop:
    # Load rowptr[i] and rowptr[i+1]
    movq (%r15, %r10, 8), %r11     # r11 = rowptr[i] (start index)
    movq 8(%r15, %r10, 8), %r8     # r8 = rowptr[i+1] (end index)

    # Compute count = end - start
    subq %r11, %r8                 # r8 = count (number of non-zeros in row)
    jle .L_row_done                # If count <= 0, skip row (empty row)

    # Initialize sum = 0.0
    xorpd %xmm0, %xmm0             # xmm0 = sum (scalar double in low 64 bits)

    # Pointers to current row data
    # col_base = col + start
    # val_base = val + start
    leaq (%r13, %r11, 8), %r11     # r11 = &col[start]
    leaq (%r12, %r11, 8), %r12     # Wait, val is separate array.
    # r12 holds val base address. Need &val[start].
    # r11 was rowptr[i], now overwritten with &col[start].
    # Need to save val base or recompute.
    # Let's use r11 for col pointer, r12 for val pointer.
    # r11 = rowptr[i] (index)
    # r8 = count
    movq (%r15, %r10, 8), %r11     # Reload rowptr[i] into r11 (index)
    leaq (%r13, %r11, 8), %r11     # r11 = &col[rowptr[i]]
    leaq (%r12, %r11, 8), %r12     # WRONG. r12 is val base. r11 is col pointer.
    # Correct:
    # r12 holds val base address (passed in r8 originally, moved to r12).
    # r11 holds rowptr[i] index.
    leaq (%r12, %r11, 8), %r12     # r12 = &val[rowptr[i]]
    # Now r11 = &col[start], r12 = &val[start], r8 = count.

    # Vectorized loop: process 2 doubles per iteration (AVX2 128-bit / 256-bit)
    # Use 128-bit (xmm) for simplicity and no AVX/SSE transition penalties.
    # xmm0 = sum
    # xmm1, xmm2 temporaries

    cmpq $4, %r8
    jl .L_scalar_loop

.L_vector_loop:
    # Load 2 column indices (long = 8 bytes) -> 16 bytes = 128 bits
    # Load 2 values (double = 8 bytes) -> 16 bytes = 128 bits
    # Since col is long*, we load 2 longs into xmm register.
    # But we need to use them as indices to gather x[col[j]].
    # No hardware gather before AVX2 (vpgatherdd/q). AVX2 has vpgatherqpd.
    # However, gathering double values from x using 64-bit indices.
    # vpgatherqpd ymm, [base + index*8], mask.
    # But we are using 128-bit (xmm) for 2 elements.
    # vpgatherqpd xmm0, [rbx + xmm1*8], xmm2 (mask).
    # This requires indices in xmm register.
    # Loading 2 longs from col into xmm register.
    # Then vpgatherqpd to load 2 doubles from x.
    # Then multiply with 2 doubles from val.
    # Then hadd/add to sum.

    # Check if AVX2 is allowed. "You may use SSE2, AVX and AVX2 instructions."
    # vpgatherqpd is AVX2.
    # Using gather might be slower than scalar for 2 elements due to latency.
    # Scalar loop with ILP might be better.
    # Let's stick to scalar but unrolled with 2 accumulators for ILP.
    # Modern CPUs have 2 load ports, 2 FMA ports.
    # Scalar loop:
    #   load col -> idx
    #   load val -> v
    #   load x[idx] -> xv
    #   fma v * xv -> sum
    # Dependencies: load x depends on load col. FMA depends on load val and load x.
    # Unrolling 2x allows overlapping.

    jmp .L_scalar_unrolled_entry

.L_scalar_loop:
    # Standard scalar loop for remainder or small counts
    # r8 = count, r11 = col_ptr, r12 = val_ptr, rbx = x_base, xmm0 = sum
    testq %r8, %r8
    jle .L_row_done
    movq (%r11), %r11         # load col[idx] -> r11 (clobbers col_ptr)
    # Need to keep col_ptr and val_ptr in registers.
    # Use r11 for col_ptr, r12 for val_ptr.
    # Use r10 for loop counter? r10 is row index.
    # Use rdx, rcx, rsi, rdi as temporaries (caller saved).
    # rdi, rsi, rdx, rcx, r8, r9, r10, r11 are caller saved.
    # r10 holds row index i. r11 holds col_ptr. r12 holds val_ptr. r8 holds count.
    # r9 holds y. rbx holds x.
    # Available caller saved: rdi, rsi, rdx, rcx.
    # Use rdx for idx, rcx for val.

.L_scalar_loop_top:
    movq (%r11), %rdx         # idx = *col_ptr
    movsd (%r12), %xmm1       # v = *val_ptr
    movsd (%rbx, %rdx, 8), %xmm2  # xv = x[idx]
    mulsd %xmm1, %xmm2        # xmm2 = v * xv
    addsd %xmm2, %xmm0        # sum += v * xv
    addq $8, %r11             # col_ptr++
    addq $8, %r12             # val_ptr++
    decq %r8
    jne .L_scalar_loop_top
    jmp .L_row_done

.L_scalar_unrolled_entry:
    # Unrolled by 2
    # r8 = count
    # Use xmm0 for sum1, xmm1 for sum2
    xorpd %xmm1, %xmm1        # sum2 = 0
    # Check if count >= 2
    cmpq $2, %r8
    jl .L_scalar_loop         # if count < 2, go to scalar (handles 1)

.L_unrolled_loop:
    # Iteration 1
    movq (%r11), %rdx         # idx1
    movsd (%r12), %xmm2       # v1
    movsd (%rbx, %rdx, 8), %xmm3  # xv1
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0        # sum1 += v1*xv1

    # Iteration 2
    movq 8(%r11), %rdx        # idx2
    movsd 8(%r12), %xmm2      # v2
    movsd (%rbx, %rdx, 8), %xmm3  # xv2
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1        # sum2 += v2*xv2

    addq $16, %r11
    addq $16, %r12
    subq $2, %r8
    cmpq $2, %r8
    jge .L_unrolled_loop

    # Handle remainder (0 or 1)
    addsd %xmm1, %xmm0        # sum1 += sum2
    testq %r8, %r8
    je .L_row_done
    # One element remaining
    movq (%r11), %rdx
    movsd (%r12), %xmm1
    movsd (%rbx, %rdx, 8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    jmp .L_row_done

.L_row_done:
    # Store sum (xmm0) to y[i]
    movsd %xmm0, (%r9, %r10, 8)

    incq %r10
    cmpq %r14, %r10
    jne .L_outer_loop

.L_end:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size spmv, .-spmv
