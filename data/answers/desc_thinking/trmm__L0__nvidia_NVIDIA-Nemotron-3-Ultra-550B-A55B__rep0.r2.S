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
    movq    %rcx, %r11          # r11 = B base (constant)

    # Compute constant strides (in bytes)
    leaq    (%r15,%r15,8), %r13     # r13 = stride_A = m * 8
    leaq    (%r14,%r14,8), %r12     # r12 = stride_B = n * 8

    # Broadcast alpha to ymm0 (all four lanes)
    vbroadcastsd  %xmm0, %ymm0

    # Initialize running pointers for i = 0
    xorq    %rbx, %rbx              # rbx = i = 0
    movq    %r11, %r9               # r9 = B_i_ptr (row i of B)
    movq    %rbp, %r10              # r10 = A_col_base (A + i*8)

.loop_i:
    cmpq    %r15, %rbx
    jge     .end_i

    # k_count = m - i - 1
    movq    %r15, %rax
    subq    %rbx, %rax
    decq    %rax                    # rax = k_count
    movq    %rax, %r8               # r8 = k_count (save for this i)

    # B_k_ptr_start = B_i_ptr + stride_B
    leaq    (%r9,%r12), %rsi        # rsi = B_k_ptr_start
    # A_col_ptr = A_col_base + stride_A
    leaq    (%r10,%r13), %rcx       # rcx = A_col_ptr

    # Limit for vectorized column loop (4 columns = 32 bytes)
    movq    %r12, %rdi
    subq    $32, %rdi               # rdi = stride_B - 32 (signed limit)

    xorq    %rdx, %rdx              # rdx = j_offset = 0

    testq   %r8, %r8
    jz      .vector_loop_no_k

.vector_loop_with_k:
    cmpq    %rdi, %rdx
    jg      .vector_done_with_k

    # Load B[i, j_offset:j_offset+3] into ymm1
    vmovupd (%r9,%rdx), %ymm1

    # Set up k-loop counter
    movq    %r8, %r14               # r14 = k loop counter

.loop_k:
    # Load A[k, i] and broadcast
    vmovsd  (%rcx), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Load B[k, j_offset:j_offset+3]
    vmovupd (%rsi,%rdx), %ymm2

    # FMA: ymm1 = ymm1 + ymm3 * ymm2
    vfmadd231pd %ymm3, %ymm2, %ymm1

    # Advance pointers for next k
    addq    %r13, %rcx              # A_ptr += stride_A
    addq    %r12, %rsi              # B_k_ptr += stride_B

    decq    %r14
    jnz     .loop_k

    # Multiply by alpha
    vmulpd  %ymm0, %ymm1, %ymm1

    # Store result
    vmovupd %ymm1, (%r9,%rdx)

    # Restore k-loop start pointers for next column chunk
    leaq    (%r10,%r13), %rcx
    leaq    (%r9,%r12), %rsi

    addq    $32, %rdx               # j_offset += 32 (4 columns)
    jmp     .vector_loop_with_k

.vector_done_with_k:
    jmp     .remainder_loop

.vector_loop_no_k:
    cmpq    %rdi, %rdx
    jg      .vector_done_no_k

    vmovupd (%r9,%rdx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r9,%rdx)

    addq    $32, %rdx
    jmp     .vector_loop_no_k

.vector_done_no_k:
    # fall through to remainder

.remainder_loop:
    cmpq    %r12, %rdx
    jae     .end_remainder

    # Load B[i, j]
    vmovsd  (%r9,%rdx), %xmm1

    testq   %r8, %r8
    jz      .remainder_no_k

    # Set up pointers for k loop
    movq    %r8, %r14
    leaq    (%r10,%r13), %rcx
    leaq    (%r9,%r12), %rsi

.loop_k_rem:
    vmovsd  (%rcx), %xmm3
    vmovsd  (%rsi,%rdx), %xmm2
    vfmadd231sd %xmm3, %xmm2, %xmm1

    addq    %r13, %rcx
    addq    %r12, %rsi
    decq    %r14
    jnz     .loop_k_rem

.remainder_no_k:
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9,%rdx)

    addq    $8, %rdx                # next column
    jmp     .remainder_loop

.end_remainder:
    # Update running pointers for next i
    addq    %r12, %r9               # B_i_ptr += stride_B
    leaq    8(%r10,%r13), %r10      # A_col_base += stride_A + 8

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
