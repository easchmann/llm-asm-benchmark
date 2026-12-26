.text
.globl spmv
.type spmv, @function
spmv:
    .cfi_startproc
    # Function arguments (System V AMD64 ABI):
    # RDI = nrows, RSI = ncols, RDX = rowptr, RCX = col
    # R8  = val,   R9  = x
    # [RSP+8] = y (7th argument on stack)

    # Prologue: save callee-saved registers we will use
    pushq   %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    pushq   %rbp
    .cfi_def_cfa_offset 24
    .cfi_offset %rbp, -24
    pushq   %r12
    .cfi_def_cfa_offset 32
    .cfi_offset %r12, -32
    pushq   %r13
    .cfi_def_cfa_offset 40
    .cfi_offset %r13, -40
    pushq   %r14
    .cfi_def_cfa_offset 48
    .cfi_offset %r14, -48
    pushq   %r15
    .cfi_def_cfa_offset 56
    .cfi_offset %r15, -56

    # Load arguments into callee-saved registers for the loop
    movq    %rdi, %r13        # %r13 = nrows
    movq    %rdx, %r14        # %r14 = rowptr
    movq    %rcx, %r15        # %r15 = col
    movq    %r8,  %rbx        # %rbx = val
    movq    %r9,  %rbp        # %rbp = x
    movq    8(%rsp), %r12     # %r12 = y (from stack: 6 pushes * 8 = 48, ret addr 8 -> 56. Args at 56+8=64? Wait.)
    # Stack layout at entry: ret addr at 0(%rsp).
    # After 6 pushes (rbx, rbp, r12, r13, r14, r15), %rsp points to saved %r15.
    # Saved registers: 0(%rsp)=r15, 8=%r14, 16=%r13, 24=%r12, 32=%rbp, 40=%rbx.
    # Return address at 48(%rsp).
    # 7th argument (y) at 56(%rsp).
    movq    56(%rsp), %r12    # %r12 = y

    # Initialize loop counter i = 0
    xorq    %rax, %rax        # %rax = i (row index)

.L_outer_loop:
    cmpq    %r13, %rax
    jge     .L_outer_done     # if (i >= nrows) exit

    # Load rowptr[i] and rowptr[i+1]
    movq    (%r14,%rax,8), %rdi       # %rdi = rowptr[i] (start index)
    movq    8(%r14,%rax,8), %rsi      # %rsi = rowptr[i+1] (end index)

    # Check for empty row
    cmpq    %rdi, %rsi
    je      .L_empty_row

    # Initialize accumulator sum = 0.0
    vxorpd  %xmm0, %xmm0, %xmm0       # %xmm0 = sum (lower 64 bits)

    # Pointers to col[start] and val[start]
    leaq    (%r15,%rdi,8), %rcx       # %rcx = &col[start]
    leaq    (%rbx,%rdi,8), %rdx       # %rdx = &val[start]

    # Align loop: process scalar until val pointer is 32-byte aligned
    # Alignment check: (address & 31) == 0
.L_align_loop:
    testq   $31, %rdx
    jz      .L_vector_loop
    cmpq    %rsi, %rdi
    jge     .L_scalar_cleanup_done    # Should not happen if row not empty, but safe

    # Scalar iteration
    movq    (%rcx), %r8               # col_idx
    movsd   (%rdx), %xmm1             # val
    mulsd   (%rbp,%r8,8), %xmm1       # val * x[col_idx]
    addsd   %xmm1, %xmm0              # sum += ...
    addq    $8, %rcx
    addq    $8, %rdx
    incq    %rdi
    jmp     .L_align_loop

.L_vector_loop:
    # Vectorized loop: process 4 elements per iteration (AVX2, 256-bit = 4 doubles)
    # Check if at least 4 elements remain: rdi + 4 <= rsi
    leaq    4(%rdi), %r8
    cmpq    %rsi, %r8
    jg      .L_vector_done

    # Pre-increment pointers for 4 elements? No, load relative to current.
.L_vector_body:
    # Load 4 column indices (64-bit integers) from %rcx
    vmovdqu (%rcx), %ymm1             # Load 4 longs (col indices)
    # Convert to double indices for gather? No, gather uses int indices.
    # vgatherqpd requires indices in ymm register (qword indices).
    # Scale indices by 8 (size of double) for gather.
    # But vgatherqpd scales by 8 automatically if scale=8.
    # Indices in %ymm1 are column numbers. We need addresses x + col*8.
    # vgatherqpd (%rbp, %ymm1, 8), %ymm2
    vgatherqpd (%rbp,%ymm1,8), %ymm2  # Load 4 x values

    # Load 4 values from val array (%rdx)
    vmovupd (%rdx), %ymm3             # Load 4 doubles (val)

    # Multiply: val * x
    vmulpd  %ymm2, %ymm3, %ymm3       # %ymm3 = val * x

    # Horizontal add of %ymm3 into %xmm0 (scalar sum)
    # Extract high 128 bits
    vextractf128 $1, %ymm3, %xmm4
    addpd   %xmm4, %xmm3              # Add high to low (xmm3 holds low 128)
    haddpd  %xmm3, %xmm3              # Horizontal add low 128: xmm3[0]+=xmm3[1]
    addsd   %xmm3, %xmm0              # Add to scalar accumulator

    # Advance pointers by 4 elements (32 bytes)
    addq    $32, %rcx
    addq    $32, %rdx
    addq    $4,  %rdi

    # Loop condition
    leaq    4(%rdi), %r8
    cmpq    %rsi, %r8
    jle     .L_vector_body

.L_vector_done:
    # Scalar cleanup for remaining 0-3 elements
    cmpq    %rsi, %rdi
    jge     .L_scalar_cleanup_done

.L_scalar_cleanup:
    movq    (%rcx), %r8
    movsd   (%rdx), %xmm1
    mulsd   (%rbp,%r8,8), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rcx
    addq    $8, %rdx
    incq    %rdi
    cmpq    %rsi, %rdi
    jl      .L_scalar_cleanup

.L_scalar_cleanup_done:
    # Store result
    movsd   %xmm0, (%r12,%rax,8)

.L_empty_row:
    incq    %rax
    jmp     .L_outer_loop

.L_outer_done:
    # Epilogue
    popq    %r15
    .cfi_def_cfa_offset 48
    popq    %r14
    .cfi_def_cfa_offset 40
    popq    %r13
    .cfi_def_cfa_offset 32
    popq    %r12
    .cfi_def_cfa_offset 24
    popq    %rbp
    .cfi_def_cfa_offset 16
    popq    %rbx
    .cfi_def_cfa_offset 8
    ret
    .cfi_endproc
.size spmv, .-spmv
