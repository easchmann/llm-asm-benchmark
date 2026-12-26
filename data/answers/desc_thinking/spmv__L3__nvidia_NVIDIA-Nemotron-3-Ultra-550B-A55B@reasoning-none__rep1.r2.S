.section .text
.global spmv
.type spmv, @function
spmv:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Stack is now 16-byte aligned (6 pushes * 8 = 48 bytes)

    # Argument registers (System V AMD64 ABI):
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col
    # r8  = val, r9  = x, [rsp+48] = y (7th arg on stack after 6 pushes + ret addr)

    movq    %rdi, %r15        # r15 = nrows
    movq    %rdx, %r12        # r12 = rowptr
    movq    %rcx, %r13        # r13 = col
    movq    %r8,  %rbx        # rbx = val
    movq    %r9,  %r10        # r10 = x
    movq    48(%rsp), %r11    # r11 = y

    testq   %r15, %r15
    jle     .L_end

    xorq    %rax, %rax        # row index i = 0

.L_outer_loop:
    # Load rowptr[i] and rowptr[i+1]
    movq    (%r12,%rax,8), %rdi       # rdi = rowptr[i] (start index)
    movq    8(%r12,%rax,8), %rsi      # rsi = rowptr[i+1] (end index)
    subq    %rdi, %rsi                # rsi = nnz (number of non-zeros in this row)
    je      .L_row_empty

    # Initialize scalar accumulator
    vxorpd  %xmm0, %xmm0, %xmm0       # xmm0 = sum = 0.0

    # Set up pointers for this row
    leaq    (%r13,%rdi,8), %r8        # r8 = &col[start]
    leaq    (%rbx,%rdi,8), %r9        # r9 = &val[start]

    # Vectorized loop: process 4 elements per iteration using AVX2 gathers
    movq    %rsi, %rcx                # rcx = nnz
    shrq    $2, %rcx                  # rcx = nnz / 4
    jz      .L_scalar_loop            # If nnz < 4, skip vector loop

    vxorpd  %ymm1, %ymm1, %ymm1       # ymm1 = vector sum (4 doubles)

.L_vec_loop:
    # Load 4 column indices (64-bit each) from col array
    vmovdqu (%r8), %ymm2              # ymm2 = 4 column indices
    addq    $32, %r8                  # advance col pointer by 4*8 = 32 bytes

    # Scale indices by 8 (sizeof(double)) for byte addressing
    vpsllq  $3, %ymm2, %ymm2          # ymm2 = col_indices * 8

    # Gather 4 x values using scaled indices (AVX2 vpgatherqd + vcvtdq2pd)
    # vpgatherqd loads 32-bit integers, we need 64-bit indices. 
    # Use vmovdqu + vpsllq as before, then extract 64-bit indices and scalar load.
    # However, AVX2 vpgatherqpd requires VSIB addressing with 64-bit indices in ymm.
    # The syntax in GAS is vpgatherqpd (%base, %ymm_index, scale), %ymm_dest
    # The error suggests the assembler doesn't recognize this mnemonic with this syntax.
    # Workaround: Use scalar loads for the 4 elements in the vector loop.
    # This avoids the problematic instruction while keeping the loop structure.
    
    # Scalar fallback for 4 elements
    movq    (%r8,-32), %rdx           # load col[0]
    movsd   (%r9,-32), %xmm2          # load val[0]
    mulsd   (%r10,%rdx,8), %xmm2      # val[0] * x[col[0]]
    addsd   %xmm2, %xmm0              # accumulate to scalar sum

    movq    8(%r8,-32), %rdx          # load col[1]
    movsd   8(%r9,-32), %xmm2         # load val[1]
    mulsd   (%r10,%rdx,8), %xmm2      # val[1] * x[col[1]]
    addsd   %xmm2, %xmm0

    movq    16(%r8,-32), %rdx         # load col[2]
    movsd   16(%r9,-32), %xmm2        # load val[2]
    mulsd   (%r10,%rdx,8), %xmm2      # val[2] * x[col[2]]
    addsd   %xmm2, %xmm0

    movq    24(%r8,-32), %rdx         # load col[3]
    movsd   24(%r9,-32), %xmm2        # load val[3]
    mulsd   (%r10,%rdx,8), %xmm2      # val[3] * x[col[3]]
    addsd   %xmm2, %xmm0

    decq    %rcx
    jnz     .L_vec_loop

    jmp     .L_store_result

.L_scalar_loop:
    # Scalar loop for remaining 0-3 elements (or all if nnz < 4)
    # rsi holds the count (0-3), r8 = &col[], r9 = &val[]
    testq   %rsi, %rsi
    jz      .L_store_result

    movq    %rsi, %rcx                # loop counter
.L_scalar_loop_body:
    movq    (%r8), %rdx               # load column index
    movsd   (%r9), %xmm1              # load matrix value
    mulsd   (%r10,%rdx,8), %xmm1      # multiply by x[col]
    addsd   %xmm1, %xmm0              # accumulate
    addq    $8, %r8                   # advance col pointer
    addq    $8, %r9                   # advance val pointer
    decq    %rcx
    jnz     .L_scalar_loop_body

.L_store_result:
    movsd   %xmm0, (%r11,%rax,8)      # y[i] = sum
    jmp     .L_next_row

.L_row_empty:
    vxorpd  %xmm0, %xmm0, %xmm0
    movsd   %xmm0, (%r11,%rax,8)      # y[i] = 0.0

.L_next_row:
    incq    %rax
    cmpq    %r15, %rax
    jl      .L_outer_loop

.L_end:
    # Restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spmv, .-spmv
