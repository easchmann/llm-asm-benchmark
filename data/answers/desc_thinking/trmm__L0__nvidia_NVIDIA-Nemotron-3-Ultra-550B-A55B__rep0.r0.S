.text
.globl trmm
.type trmm, @function
trmm:
    # Prologue: save callee-saved registers
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Broadcast alpha to ymm0 (all four lanes)
    vbroadcastsd  %xmm0, %ymm0

    # Save m and n in callee-saved registers
    movq    %rdi, %r15          # r15 = m
    movq    %rsi, %r11          # r11 = n

    # Compute constant strides (in bytes)
    leaq    (%r15,%r15,8), %rdx     # rdx = stride_A = m * 8
    leaq    (%r11,%r11,8), %rsi     # rsi = stride_B = n * 8

    # Precompute chunk_limit = stride_B - 32 (for 4-column vector chunks)
    movq    %rsi, %r14
    subq    $32, %r14

    # Initialize running pointers for i = 0
    movq    %r8, %rdi           # rdi = B_i_ptr = B (row 0)
    leaq    (%rcx,%rdx), %r12   # r12 = A_col_ptr = A + stride_A (element A[1,0])
    leaq    (%r8,%rsi), %r13    # r13 = B_k_ptr_start = B + stride_B (row 1)

    xorq    %rax, %rax          # rax = i = 0

.loop_i:
    cmpq    %r15, %rax
    jge     .end_i

    # Compute k_count = m - i - 1
    movq    %r15, %r10
    subq    %rax, %r10
    decq    %r10                # r10 = k_count

    xorq    %r9, %r9            # r9 = j_offset (bytes) = 0

    testq   %r10, %r10
    jz      .chunk_loop_no_k

.chunk_loop_with_k:
    cmpq    %r14, %r9
    jg      .end_chunk_loop_with_k

    # Load B[i, j_offset:j_offset+3] into ymm1
    vmovupd (%rdi,%r9), %ymm1

    # Set up pointers for k loop
    movq    %r12, %rcx          # rcx = A_ptr (starts at A[i+1, i])
    movq    %r13, %r8           # r8  = B_k_ptr (starts at B[i+1, j_offset])

.loop_k:
    # Load A[k, i] and broadcast
    vmovsd  (%rcx), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Load B[k, j_offset:j_offset+3]
    vmovupd (%r8,%r9), %ymm2

    # FMA: ymm1 = ymm1 + ymm3 * ymm2
    vfmadd231pd %ymm3, %ymm2, %ymm1

    # Advance pointers
    addq    %rdx, %rcx          # A_ptr += stride_A
    addq    %rsi, %r8           # B_k_ptr += stride_B

    decq    %r10
    jnz     .loop_k

    # Multiply by alpha
    vmulpd  %ymm0, %ymm1, %ymm1

    # Store result
    vmovupd %ymm1, (%rdi,%r9)

    addq    $32, %r9            # j_offset += 32 (4 columns)
    jmp     .chunk_loop_with_k

.end_chunk_loop_with_k:
    jmp     .remainder_loop

.chunk_loop_no_k:
    cmpq    %r14, %r9
    jg      .end_chunk_loop_no_k

    vmovupd (%rdi,%r9), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%r9)

    addq    $32, %r9
    jmp     .chunk_loop_no_k

.end_chunk_loop_no_k:

.remainder_loop:
    # Recompute k_count for remainder (r10 was consumed in vector loop)
    movq    %r15, %r10
    subq    %rax, %r10
    decq    %r10                # r10 = k_count

    cmpq    %rsi, %r9
    jae     .end_remainder

.loop_rem_col:
    cmpq    %rsi, %r9
    jae     .end_remainder

    # Load B[i, j]
    vmovsd  (%rdi,%r9), %xmm1

    testq   %r10, %r10
    jz      .no_k_rem

    # Set up pointers for k loop
    movq    %r12, %rcx
    movq    %r13, %r8

.loop_k_rem:
    vmovsd  (%rcx), %xmm3
    vmovsd  (%r8,%r9), %xmm2
    vfmadd231sd %xmm3, %xmm2, %xmm1

    addq    %rdx, %rcx
    addq    %rsi, %r8
    decq    %r10
    jnz     .loop_k_rem

.no_k_rem:
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%r9)

    addq    $8, %r9             # next column
    jmp     .loop_rem_col

.end_remainder:

    # Update running pointers for next i
    addq    %rsi, %rdi          # B_i_ptr += stride_B
    leaq    8(%r12,%rdx), %r12  # A_col_ptr += stride_A + 8
    addq    %rsi, %r13          # B_k_ptr_start += stride_B

    incq    %rax                # i++
    jmp     .loop_i

.end_i:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.size trmm, .-trmm
