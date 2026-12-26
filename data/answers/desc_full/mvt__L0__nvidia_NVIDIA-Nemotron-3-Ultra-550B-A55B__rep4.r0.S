.text
.globl mvt
.type mvt, @function
mvt:
    # Save callee-saved register RBX (used for vector loop limit)
    pushq %rbx

    # Arguments (System V AMD64 ABI):
    # RDI = n (long)
    # RSI = x1 (double*)
    # RDX = x2 (double*)
    # RCX = y_1 (const double*)
    # R8  = y_2 (const double*)
    # R9  = A (const double*, row-major n x n)

    # Compute vector loop limit: largest multiple of 4 <= n
    movq %rdi, %rbx
    andq $-4, %rbx          # RBX = n_vec_end (index limit for vectorized loops)

    # =========================================================
    # First loop: x1[i] += sum_j A[i*n + j] * y_1[j]
    # =========================================================
    xorq %r10, %r10         # R10 = i = 0
.L_outer1:
    cmpq %rdi, %r10
    jge .L_outer1_done

    # Row base address: A + i * n * 8
    movq %r10, %rax
    imulq %rdi, %rax        # RAX = i * n
    leaq (%r9,%rax,8), %rax # RAX = &A[i*n]

    # Vector accumulator (4 doubles)
    vxorpd %ymm0, %ymm0, %ymm0
    # Scalar accumulator for remainder
    vxorpd %xmm3, %xmm3, %xmm3

    xorq %r11, %r11         # R11 = j = 0

    # --- Vectorized inner loop (4 elements per iteration) ---
.L_inner1_vec:
    cmpq %rbx, %r11
    jge .L_inner1_vec_done

    vmovupd (%rcx,%r11,8), %ymm1      # load y_1[j..j+3]
    vmovupd (%rax,%r11,8), %ymm2      # load A[i*n + j..j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0   # ymm0 += ymm1 * ymm2

    addq $4, %r11
    jmp .L_inner1_vec

.L_inner1_vec_done:
    # --- Scalar remainder loop ---
.L_inner1_scalar:
    cmpq %rdi, %r11
    jge .L_inner1_scalar_done

    movsd (%rcx,%r11,8), %xmm4        # load y_1[j]
    mulsd (%rax,%r11,8), %xmm4        # multiply by A[i*n+j]
    addsd %xmm4, %xmm3                # accumulate in scalar

    incq %r11
    jmp .L_inner1_scalar

.L_inner1_scalar_done:
    # Horizontal sum of vector accumulator (ymm0) into xmm4
    vextractf128 $1, %ymm0, %xmm4     # high 128 bits
    vaddpd %xmm0, %xmm4, %xmm4        # add low 128 (xmm0) and high 128 (xmm4)
    vhaddpd %xmm4, %xmm4, %xmm4       # horizontal add: sum all 4 elements
    # Add scalar remainder
    addsd %xmm3, %xmm4

    # Update x1[i] (x1 is in RSI)
    movsd (%rsi,%r10,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%rsi,%r10,8)

    incq %r10
    jmp .L_outer1

.L_outer1_done:

    # =========================================================
    # Second loop: x2[i] += sum_j A[j*n + i] * y_2[j]
    # Implemented as j outer, i inner for contiguous memory access.
    # =========================================================
    xorq %r10, %r10         # R10 = j = 0
.L_outer2:
    cmpq %rdi, %r10
    jge .L_outer2_done

    # Broadcast y_2[j] to all lanes of ymm0
    vbroadcastsd (%r8,%r10,8), %ymm0
    # Keep a scalar copy in xmm3 for remainder loop
    vmovq %xmm0, %xmm3

    # Row base address: A + j * n * 8 (row j of A)
    movq %r10, %rax
    imulq %rdi, %rax
    leaq (%r9,%rax,8), %rax # RAX = &A[j*n]

    xorq %r11, %r11         # R11 = i = 0

    # --- Vectorized inner loop over i (4 elements per iteration) ---
.L_inner2_vec:
    cmpq %rbx, %r11
    jge .L_inner2_vec_done

    vmovupd (%rdx,%r11,8), %ymm1      # load x2[i..i+3]
    vmovupd (%rax,%r11,8), %ymm2      # load A[j*n + i..i+3]
    vfmadd231pd %ymm0, %ymm2, %ymm1   # ymm1 = ymm1 + ymm0 * ymm2
    vmovupd %ymm1, (%rdx,%r11,8)      # store back to x2

    addq $4, %r11
    jmp .L_inner2_vec

.L_inner2_vec_done:
    # --- Scalar remainder loop ---
.L_inner2_scalar:
    cmpq %rdi, %r11
    jge .L_inner2_scalar_done

    movsd (%rdx,%r11,8), %xmm1        # load x2[i]
    movsd (%rax,%r11,8), %xmm2        # load A[j*n+i]
    mulsd %xmm3, %xmm2                # multiply by y_2[j]
    addsd %xmm2, %xmm1                # accumulate
    movsd %xmm1, (%rdx,%r11,8)        # store back

    incq %r11
    jmp .L_inner2_scalar

.L_inner2_scalar_done:

    incq %r10
    jmp .L_outer2

.L_outer2_done:

    # Clean up
    vzeroupper
    popq %rbx
    ret

.size mvt, .-mvt
