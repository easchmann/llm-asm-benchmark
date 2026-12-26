.section .text
.global trmm
.type trmm, @function
trmm:
    # Function prologue: save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments from registers (System V AMD64 ABI)
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    movq %rdi, %rbp         # m
    movq %rsi, %r12         # n
    movq %rdx, %r13         # A
    movq %rcx, %r14         # B

    # Save alpha (xmm0) to stack, then load to xmm10 (callee-saved)
    subq $8, %rsp
    vmovsd %xmm0, (%rsp)
    vmovsd (%rsp), %xmm10
    addq $8, %rsp

    # Broadcast alpha to ymm10 (4 doubles)
    vbroadcastsd %xmm10, %ymm10

    # Precompute stride_A = m * 8, stride_B = n * 8
    movq %rbp, %rdi
    salq $3, %rdi               # rdi = m * 8 (stride_A)
    movq %rdi, %r15             # r15 = stride_A

    movq %r12, %rdi
    salq $3, %rdi               # rdi = n * 8 (stride_B)
    movq %rdi, %r8              # r8 = stride_B

    # Outer loop over rows i of B (0 to m-1)
    # r9 = i (row index)
    xorq %r9, %r9
.Louter_loop:
    # Inner loop over k (i to m-1)
    # r10 = k (row index of A / row index of B)
    movq %r9, %r10

    # r11 = B[i, :] destination pointer
    movq %r9, %r11
    imulq %r8, %r11             # r11 = i * stride_B
    addq %r14, %r11             # r11 = &B[i, 0]

    # Process columns in chunks of 32 (4 YMM = 32 doubles)
    movq %r12, %rbx             # rbx = remaining columns (n)
    xorq %rsi, %rsi             # rsi = column offset (bytes)

.Lcol_chunk_loop:
    cmpq $32, %rbx
    jl .Lcol_remainder

    # Initialize 4 YMM accumulators to zero
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    # Inner loop over k
    movq %r9, %r10
.Linner_loop_chunk:
    # Compute address of A[k, i]
    movq %r10, %rdi
    imulq %r15, %rdi                # rdi = k * stride_A
    addq %r13, %rdi                 # rdi = A + k * stride_A
    leaq (%rdi, %r9, 8), %rdi       # rdi = A + k*stride_A + i*8

    # Load a_ki = A[k, i] (scalar double)
    vmovsd (%rdi), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # Load B[k, col_offset : col_offset+32)
    movq %r10, %rdi
    imulq %r8, %rdi                 # rdi = k * stride_B
    addq %r14, %rdi                 # rdi = B + k * stride_B
    addq %rsi, %rdi                 # rdi = &B[k, col_offset]

    vmovupd (%rdi), %ymm5
    vmovupd 32(%rdi), %ymm6
    vmovupd 64(%rdi), %ymm7
    vmovupd 96(%rdi), %ymm8

    # FMACC: acc += a_ki * B[k, :]
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vfmadd231pd %ymm4, %ymm6, %ymm1
    vfmadd231pd %ymm4, %ymm7, %ymm2
    vfmadd231pd %ymm4, %ymm8, %ymm3

    incq %r10
    cmpq %rbp, %r10
    jl .Linner_loop_chunk

    # Multiply accumulators by alpha
    vmulpd %ymm10, %ymm0, %ymm0
    vmulpd %ymm10, %ymm1, %ymm1
    vmulpd %ymm10, %ymm2, %ymm2
    vmulpd %ymm10, %ymm3, %ymm3

    # Store result to B[i, col_offset : col_offset+32)
    vmovupd %ymm0, (%r11, %rsi)
    vmovupd %ymm1, 32(%r11, %rsi)
    vmovupd %ymm2, 64(%r11, %rsi)
    vmovupd %ymm3, 96(%r11, %rsi)

    # Next chunk
    addq $256, %rsi                 # 32 doubles * 8 bytes
    subq $32, %rbx
    jmp .Lcol_chunk_loop

.Lcol_remainder:
    # Handle remaining columns (1-31) with scalar code
    testq %rbx, %rbx
    jz .Lnext_row

    # Initialize scalar accumulators to zero
    xorq %rdx, %rdx                 # column index within remainder
.Linit_scalar_acc:
    cmpq %rbx, %rdx
    jge .Lscalar_k_loop_start
    vxorpd %xmm5, %xmm5, %xmm5
    vmovsd %xmm5, (%r11, %rsi, 8)
    incq %rdx
    jmp .Linit_scalar_acc

.Lscalar_k_loop_start:
    # r10 = k
    movq %r9, %r10
.Linner_loop_scalar:
    # Load a_ki
    movq %r10, %rdi
    imulq %r15, %rdi
    addq %r13, %rdi
    leaq (%rdi, %r9, 8), %rdi
    vmovsd (%rdi), %xmm4

    # Process remaining columns one by one
    movq %r10, %rdi
    imulq %r8, %rdi
    addq %r14, %rdi
    addq %rsi, %rdi                 # &B[k, col_offset]

    xorq %rdx, %rdx                 # column index within remainder
.Lscalar_col_loop:
    cmpq %rbx, %rdx
    jge .Lscalar_col_done

    # Load B[k, j]
    vmovsd (%rdi, %rdx, 8), %xmm5
    # Multiply: a_ki * B[k, j]
    vmulsd %xmm4, %xmm5, %xmm5
    # Load current accumulator B[i, j]
    vmovsd (%r11, %rsi, 8), %xmm6
    # Accumulate
    vaddsd %xmm5, %xmm6, %xmm6
    # Store back
    vmovsd %xmm6, (%r11, %rsi, 8)

    incq %rdx
    jmp .Lscalar_col_loop

.Lscalar_col_done:
    incq %r10
    cmpq %rbp, %r10
    jl .Linner_loop_scalar

    # Multiply remainder by alpha
    xorq %rdx, %rdx
.Lalpha_scalar_loop:
    cmpq %rbx, %rdx
    jge .Lalpha_scalar_done
    vmovsd (%r11, %rsi, 8), %xmm5
    vmulsd %xmm10, %xmm5, %xmm5
    vmovsd %xmm5, (%r11, %rsi, 8)
    incq %rdx
    jmp .Lalpha_scalar_loop

.Lalpha_scalar_done:
    # Remainder done
    # (rsi and rbx already at end)

.Lnext_row:
    incq %r9
    cmpq %rbp, %r9
    jl .Louter_loop

.Lend:
    # Epilogue: restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size trmm, .-trmm
