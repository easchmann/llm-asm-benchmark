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

    # Arguments:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    movq    %rdi, %rbx            # rbx = m
    movq    %rsi, %rbp            # rbp = n
    movq    %rdx, %r14            # r14 = A base
    movq    %rcx, %r13            # r13 = B base

    # Compute byte strides: m8 = m*8, n8 = n*8
    movq    %rbx, %r10
    shlq    $3, %r10              # r10 = m8
    movq    %rbp, %r11
    shlq    $3, %r11              # r11 = n8

    # Broadcast alpha to YMM6 (4 doubles)
    vbroadcastsd %xmm0, %ymm6

    # Initialize i = 0, B_row_i = B, A_col_start = A + m8 (for i=0, k=i+1=1)
    xorq    %r12, %r12            # r12 = i = 0
    movq    %r13, %r8             # r8 = B_row_i
    leaq    (%r14,%r10), %r14     # r14 = A_col_start = A + m8

.loop_i:
    xorq    %r9, %r9              # r9 = j_byte = 0

.column_loop:
    cmpq    %r9, %r11
    jge     .next_i               # if j_byte >= n8, done with row

    # Check if at least 4 columns (32 bytes) remain
    leaq    32(%r9), %r15
    cmpq    %r15, %r11
    jg      .scalar_column        # if n8 < j_byte+32, do scalar

    # Vector chunk: 4 columns
    vmovupd (%r8,%r9), %ymm0      # load B[i, j:j+3]

    # k-loop setup
    movq    %r12, %rdi
    incq    %rdi                  # rdi = k = i+1
    movq    %r14, %rdx            # rdx = A_col_ptr
    leaq    (%r8, %r11), %rsi     # rsi = B_row_i + n8
    addq    %r9, %rsi             # rsi = row i+1, chunk

.k_loop:
    vbroadcastsd (%rdx), %ymm4    # broadcast A[k*m + i]
    vmovupd (%rsi), %ymm5         # load B[k, j:j+3]
    vfmadd231pd %ymm4, %ymm5, %ymm0  # ymm0 += ymm4 * ymm5
    addq    %r10, %rdx            # A_col_ptr += m8
    addq    %r11, %rsi            # next row same chunk
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .k_loop

    # Multiply by alpha and store
    vmulpd  %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%r9)

    addq    $32, %r9              # advance by 4 columns (32 bytes)
    jmp     .column_loop

.scalar_column:
    vmovsd  (%r8,%r9), %xmm0      # load B[i, j]

    # k-loop setup
    movq    %r12, %rdi
    incq    %rdi
    movq    %r14, %rdx
    leaq    (%r8, %r11), %rsi     # rsi = B_row_i + n8
    addq    %r9, %rsi             # rsi = row i+1, column j

.scalar_k_loop:
    vmovsd  (%rdx), %xmm1         # A[k*m + i]
    vmovsd  (%rsi), %xmm2         # B[k*n + j]
    vfmadd231sd %xmm1, %xmm2, %xmm0
    addq    %r10, %rdx
    addq    %r11, %rsi
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .scalar_k_loop

    vmulsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%r9)

    addq    $8, %r9               # advance by 1 column (8 bytes)
    jmp     .column_loop

.next_i:
    incq    %r12
    cmpq    %rbx, %r12
    jge     .done

    addq    %r11, %r8             # B_row_i += n8
    addq    %r10, %r14            # A_col_start += m8
    addq    $8, %r14              # A_col_start += 8 (next column i)
    jmp     .loop_i

.done:
    # Epilogue: restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
