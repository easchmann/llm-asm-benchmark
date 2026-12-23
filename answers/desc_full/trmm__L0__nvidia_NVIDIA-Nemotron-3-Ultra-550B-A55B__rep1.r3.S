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
    movq    %rcx, %r13            # r13 = B base (will become B_row_i)

    # Compute byte strides: m8 = m*8, n8 = n*8
    movq    %rbx, %r10
    shlq    $3, %r10              # r10 = m8 (A row stride in bytes)
    movq    %rbp, %r11
    shlq    $3, %r11              # r11 = n8 (B row stride in bytes)

    # Broadcast alpha to YMM6 (4 doubles)
    vbroadcastsd %xmm0, %ymm6

    # Compute n_chunks = n / 4, rem_cols = n % 4
    movq    %rbp, %rax
    xorq    %rdx, %rdx
    movq    $4, %rsi
    divq    %rsi                  # rax = n_chunks, rdx = rem_cols
    movq    %rax, %r8             # r8 = n_chunks
    movq    %rdx, %r9             # r9 = rem_cols

    # Compute n_groups = n_chunks / 4, rem_chunks = n_chunks % 4
    movq    %r8, %rax
    xorq    %rdx, %rdx
    divq    %rsi                  # rax = n_groups, rdx = rem_chunks
    movq    %rax, %r15            # r15 = n_groups
    movq    %rdx, %r8             # r8 = rem_chunks (reuse r8)

    # Initialize i = 0, B_row_i = B, A_col_start = A + m8 (for i=0, k=i+1=1)
    xorq    %r12, %r12            # r12 = i = 0
    leaq    (%r14,%r10), %r14     # r14 = A_col_start = A + m8

.loop_i:
    # rsi will point to current column group base within row i
    movq    %r13, %rsi            # rsi = B_row_i (start of row)

    # Process full groups (4 chunks = 16 columns per group)
    testq   %r15, %r15
    jz      .rem_chunks

    xorq    %rcx, %rcx            # rcx = group index

.loop_groups:
    # Load 4 accumulators (each 4 doubles = 16 columns total)
    vmovupd (%rsi), %ymm0
    vmovupd 32(%rsi), %ymm1
    vmovupd 64(%rsi), %ymm2
    vmovupd 96(%rsi), %ymm3

    # k loop: k from i+1 to m-1
    movq    %r12, %rdi
    incq    %rdi                  # rdi = k = i+1
    movq    %r14, %rax            # rax = A_col_ptr
    leaq    (%rsi,%r11), %rdx     # rdx = B_row_k_group_base = group_base + n8

.loop_k:
    vbroadcastsd (%rax), %ymm4    # broadcast A[k*m + i]
    vmovupd (%rdx), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vmovupd 32(%rdx), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm1
    vmovupd 64(%rdx), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm2
    vmovupd 96(%rdx), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm3

    addq    %r10, %rax            # A_col_ptr += m8
    addq    %r11, %rdx            # B_row_k_group_base += n8
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .loop_k

    # Multiply by alpha and store
    vmulpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm6, %ymm1, %ymm1
    vmulpd  %ymm6, %ymm2, %ymm2
    vmulpd  %ymm6, %ymm3, %ymm3
    vmovupd %ymm0, (%rsi)
    vmovupd %ymm1, 32(%rsi)
    vmovupd %ymm2, 64(%rsi)
    vmovupd %ymm3, 96(%rsi)

    # Next group
    addq    $128, %rsi            # advance by 16 columns (128 bytes)
    incq    %rcx
    cmpq    %r15, %rcx
    jl      .loop_groups

.rem_chunks:
    # Process remainder chunks (1-3 chunks of 4 columns each)
    testq   %r8, %r8
    jz      .rem_cols

    # rsi points to first remainder chunk base (either start of row or after last group)
    cmpq    $1, %r8
    jl      .rem_chunks_done
    vmovupd (%rsi), %ymm0
    cmpq    $2, %r8
    jl      .rem_one_chunk
    vmovupd 32(%rsi), %ymm1
    cmpq    $3, %r8
    jl      .rem_two_chunks
    vmovupd 64(%rsi), %ymm2

.rem_three_chunks:
    movq    %r12, %rdi
    incq    %rdi
    movq    %r14, %rax
    leaq    (%rsi,%r11), %rdx
.loop_k_3:
    vbroadcastsd (%rax), %ymm4
    vmovupd (%rdx), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vmovupd 32(%rdx), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm1
    vmovupd 64(%rdx), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm2
    addq    %r10, %rax
    addq    %r11, %rdx
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .loop_k_3
    vmulpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm6, %ymm1, %ymm1
    vmulpd  %ymm6, %ymm2, %ymm2
    vmovupd %ymm0, (%rsi)
    vmovupd %ymm1, 32(%rsi)
    vmovupd %ymm2, 64(%rsi)
    jmp     .rem_chunks_done

.rem_two_chunks:
    movq    %r12, %rdi
    incq    %rdi
    movq    %r14, %rax
    leaq    (%rsi,%r11), %rdx
.loop_k_2:
    vbroadcastsd (%rax), %ymm4
    vmovupd (%rdx), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vmovupd 32(%rdx), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm1
    addq    %r10, %rax
    addq    %r11, %rdx
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .loop_k_2
    vmulpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm6, %ymm1, %ymm1
    vmovupd %ymm0, (%rsi)
    vmovupd %ymm1, 32(%rsi)
    jmp     .rem_chunks_done

.rem_one_chunk:
    movq    %r12, %rdi
    incq    %rdi
    movq    %r14, %rax
    leaq    (%rsi,%r11), %rdx
.loop_k_1:
    vbroadcastsd (%rax), %ymm4
    vmovupd (%rdx), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm0
    addq    %r10, %rax
    addq    %r11, %rdx
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .loop_k_1
    vmulpd  %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)

.rem_chunks_done:

.rem_cols:
    # Scalar remainder for columns not multiple of 4
    testq   %r9, %r9
    jz      .next_i

    # start_col = n - rem_cols
    movq    %rbp, %rax
    subq    %r9, %rax             # rax = start_col
    shlq    $3, %rax              # rax = start_col * 8 (byte offset)
    addq    %r13, %rax            # rax = address of first scalar column in row i
    movq    %r9, %rcx             # rcx = rem_cols (loop count)

.scalar_j_loop:
    vmovsd  (%rax), %xmm0

    # column offset from row start
    movq    %rax, %r8
    subq    %r13, %r8             # r8 = column_offset

    # k loop
    movq    %r12, %rdi
    incq    %rdi                  # k = i+1
    movq    %r14, %rdx            # rdx = A_col_ptr
    leaq    (%r13,%r11), %rsi     # rsi = B_row_k_base = row i+1 base

.scalar_k_loop:
    vmovsd  (%rdx), %xmm1         # A[k*m + i]
    vmovsd  (%rsi,%r8), %xmm2     # B[k*n + j]
    vfmadd231sd %xmm1, %xmm2, %xmm0
    addq    %r10, %rdx            # A_col_ptr += m8
    addq    %r11, %rsi            # B_row_k_base += n8
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .scalar_k_loop

    # Multiply by alpha and store
    vmulsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)

    addq    $8, %rax              # next column (8 bytes)
    decq    %rcx
    jnz     .scalar_j_loop

.next_i:
    # Update for next i
    incq    %r12
    cmpq    %rbx, %r12
    jge     .done

    addq    %r11, %r13            # B_row_i += n8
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
