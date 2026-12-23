.text
.globl trmm
.type trmm, @function
trmm:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
    movq    %rdi, %r15          # r15 = m
    movq    %rsi, %r14          # r14 = n
    movq    %rdx, %rbp          # rbp = A (base)
    movq    %rcx, %r11          # r11 = B_i_ptr (running pointer for row i of B)

    # Compute constant strides (in bytes)
    leaq    (%r15,%r15,8), %r13     # r13 = stride_A = m * 8
    leaq    (%r14,%r14,8), %r12     # r12 = stride_B = n * 8

    # Broadcast alpha to ymm0 (all four lanes)
    vbroadcastsd  %xmm0, %ymm0

    # Initialize running pointers for i = 0
    # A_col_ptr = A + stride_A (element A[1,0])
    leaq    (%rbp,%r13), %r10       # r10 = A_col_ptr
    # B_k_ptr_start = B + stride_B (row 1)
    # We'll compute it per i as r11 + r12

    xorq    %rbx, %rbx              # rbx = i = 0

.loop_i:
    cmpq    %r15, %rbx
    jge     .end_i

    # k_count = m - i - 1
    movq    %r15, %rax
    subq    %rbx, %rax
    decq    %rax                    # rax = k_count
    movq    %rax, %r8               # r8 = k_count (save for this i)

    # B_k_ptr_start = B_i_ptr + stride_B
    leaq    (%r11,%r12), %rsi       # rsi = B_k_ptr_start

    # Limit for vectorized column loop (4 columns = 32 bytes)
    movq    %r12, %rdi
    subq    $32, %rdi               # rdi = stride_B - 32

    xorq    %r9, %r9                # r9 = j_offset = 0

    testq   %r8, %r8
    jz      .chunk_loop_no_k

.chunk_loop_with_k:
    cmpq    %rdi, %r9
    jg      .end_chunk_loop_with_k

    # Load B[i, j_offset:j_offset+3] into ymm1
    vmovupd (%r11,%r9), %ymm1

    # Set up pointers for k loop
    movq    %r10, %rcx              # rcx = A_ptr (starts at A_col_ptr)
    movq    %rsi, %rdi              # rdi = B_k_ptr (starts at B_k_ptr_start)
    movq    %r8, %rdx               # rdx = k loop counter

.loop_k:
    # Load A[k, i] and broadcast
    vmovsd  (%rcx), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Load B[k, j_offset:j_offset+3]
    vmovupd (%rdi,%r9), %ymm2

    # FMA: ymm1 = ymm1 + ymm3 * ymm2
    vfmadd231pd %ymm3, %ymm2, %ymm1

    # Advance pointers
    addq    %r13, %rcx              # A_ptr += stride_A
    addq    %r12, %rdi              # B_k_ptr += stride_B

    decq    %rdx
    jnz     .loop_k

    # Multiply by alpha
    vmulpd  %ymm0, %ymm1, %ymm1

    # Store result
    vmovupd %ymm1, (%r11,%r9)

    addq    $32, %r9                # j_offset += 32 (4 columns)
    jmp     .chunk_loop_with_k

.end_chunk_loop_with_k:
    jmp     .remainder_loop

.chunk_loop_no_k:
    cmpq    %rdi, %r9
    jg      .end_chunk_loop_no_k

    vmovupd (%r11,%r9), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%r9)

    addq    $32, %r9
    jmp     .chunk_loop_no_k

.end_chunk_loop_no_k:

.remainder_loop:
    # r8 still holds k_count, r9 = j_offset, r10 = A_col_ptr, rsi = B_k_ptr_start
    cmpq    %r12, %r9
    jae     .end_remainder

.loop_rem_col:
    cmpq    %r12, %r9
    jae     .end_remainder

    # Load B[i, j]
    vmovsd  (%r11,%r9), %xmm1

    testq   %r8, %r8
    jz      .no_k_rem

    # Set up pointers for k loop
    movq    %r10, %rcx
    movq    %rsi, %rdi
    movq    %r8, %rdx

.loop_k_rem:
    vmovsd  (%rcx), %xmm3
    vmovsd  (%rdi,%r9), %xmm2
    vfmadd231sd %xmm3, %xmm2, %xmm1

    addq    %r13, %rcx
    addq    %r12, %rdi
    decq    %rdx
    jnz     .loop_k_rem

.no_k_rem:
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r11,%r9)

    addq    $8, %r9                 # next column
    jmp     .loop_rem_col

.end_remainder:

    # Update running pointers for next i
    addq    %r12, %r11              # B_i_ptr += stride_B
    leaq    8(%r10,%r13), %r10      # A_col_ptr += stride_A + 8

    incq    %rbx                    # i++
    jmp     .loop_i

.end_i:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size trmm, .-trmm
