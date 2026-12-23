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

    # Broadcast alpha to YMM6 (4 doubles)
    vbroadcastsd %xmm0, %ymm6

    # Compute n_chunks = n / 4, rem_cols = n % 4
    movq    %rbp, %rax
    xorq    %rdx, %rdx
    movq    $4, %rsi
    divq    %rsi                  # rax = n_chunks, rdx = rem_cols
    movq    %rax, %r10            # r10 = n_chunks
    movq    %rdx, %r9             # r9 = rem_cols

    # Compute n_groups = n_chunks / 4, rem_chunks = n_chunks % 4
    movq    %r10, %rax
    xorq    %rdx, %rdx
    divq    %rsi                  # rax = n_groups, rdx = rem_chunks
    movq    %rax, %r15            # r15 = n_groups
    movq    %rdx, %r8             # r8 = rem_chunks

    # Initialize i = 0, B_row_i = B, A_col_start = A + m (for i=0, k=i+1=1)
    xorq    %r12, %r12            # r12 = i = 0
    leaq    (%r14,%rbx), %r14     # r14 = A_col_start = A + m

.loop_i:
    # r11 will point to current column group base within row i
    movq    %r13, %r11            # r11 = B_row_i (start of row)

    # Process full groups (4 chunks = 16 columns per group)
    testq   %r15, %r15
    jz      .rem_chunks

    xorq    %r10, %r10            # r10 = group index

.loop_groups:
    # Load 4 accumulators (each 4 doubles = 16 columns total)
    vmovupd (%r11), %ymm0
    vmovupd 32(%r11), %ymm1
    vmovupd 64(%r11), %ymm2
    vmovupd 96(%r11), %ymm3

    # k loop: k from i+1 to m-1
    movq    %r12, %rdi
    incq    %rdi                  # rdi = k = i+1
    movq    %r14, %rax            # rax = A_col_ptr
    leaq    (%r11,%rbp), %rsi     # rsi = B_row_k_group_base = group_base + n

.loop_k:
    vbroadcastsd (%rax), %ymm4    # broadcast A[k*m + i]
    vmovupd (%rsi), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vmovupd 32(%rsi), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm1
    vmovupd 64(%rsi), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm2
    vmovupd 96(%rsi), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm3

    addq    %rbx, %rax            # A_col_ptr += m
    addq    %rbp, %rsi            # B_row_k_group_base += n
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .loop_k

    # Multiply by alpha and store
    vmulpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm6, %ymm1, %ymm1
    vmulpd  %ymm6, %ymm2, %ymm2
    vmulpd  %ymm6, %ymm3, %ymm3
    vmovupd %ymm0, (%r11)
    vmovupd %ymm1, 32(%r11)
    vmovupd %ymm2, 64(%r11)
    vmovupd %ymm3, 96(%r11)

    # Next group
    addq    $128, %r11            # advance by 16 columns (128 bytes)
    incq    %r10
    cmpq    %r15, %r10
    jl      .loop_groups

.rem_chunks:
    # Process remainder chunks (1-3 chunks of 4 columns each)
    testq   %r8, %r8
    jz      .rem_cols

    # r11 points to first remainder chunk base (either start of row or after last group)
    cmpq    $1, %r8
    jl      .rem_chunks_done
    vmovupd (%r11), %ymm0
    cmpq    $2, %r8
    jl      .rem_one_chunk
    vmovupd 32(%r11), %ymm1
    cmpq    $3, %r8
    jl      .rem_two_chunks
    vmovupd 64(%r11), %ymm2

.rem_three_chunks:
    movq    %r12, %rdi
    incq    %rdi
    movq    %r14, %rax
    leaq    (%r11,%rbp), %rsi
.loop_k_3:
    vbroadcastsd (%rax), %ymm4
    vmovupd (%rsi), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vmovupd 32(%rsi), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm1
    vmovupd 64(%rsi), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm2
    addq    %rbx, %rax
    addq    %rbp, %rsi
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .loop_k_3
    vmulpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm6, %ymm1, %ymm1
    vmulpd  %ymm6, %ymm2, %ymm2
    vmovupd %ymm0, (%r11)
    vmovupd %ymm1, 32(%r11)
    vmovupd %ymm2, 64(%r11)
    jmp     .rem_chunks_done

.rem_two_chunks:
    movq    %r12, %rdi
    incq    %rdi
    movq    %r14, %rax
    leaq    (%r11,%rbp), %rsi
.loop_k_2:
    vbroadcastsd (%rax), %ymm4
    vmovupd (%rsi), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vmovupd 32(%rsi), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm1
    addq    %rbx, %rax
    addq    %rbp, %rsi
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .loop_k_2
    vmulpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm6, %ymm1, %ymm1
    vmovupd %ymm0, (%r11)
    vmovupd %ymm1, 32(%r11)
    jmp     .rem_chunks_done

.rem_one_chunk:
    movq    %r12, %rdi
    incq    %rdi
    movq    %r14, %rax
    leaq    (%r11,%rbp), %rsi
.loop_k_1:
    vbroadcastsd (%rax), %ymm4
    vmovupd (%rsi), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm0
    addq    %rbx, %rax
    addq    %rbp, %rsi
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .loop_k_1
    vmulpd  %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)

.rem_chunks_done:

.rem_cols:
    # Scalar remainder for columns not multiple of 4
    testq   %r9, %r9
    jz      .next_i

    # start_col = n - rem_cols
    movq    %rbp, %rdi
    subq    %r9, %rdi             # rdi = j (start column)
    movq    %r9, %rcx             # rcx = rem_cols (loop count)

.scalar_j_loop:
    # Load B[i][j]
    vmovsd  (%r13,%rdi,8), %xmm0

    # k loop
    leaq    (%r13,%rbp), %rsi     # rsi = B_row_k_base = B_row_i + n
    movq    %r14, %r8             # r8 = A_col_ptr
    movq    %r12, %rdx
    incq    %rdx                  # k = i+1

.scalar_k_loop:
    vmovsd  (%r8), %xmm1          # A[k*m + i]
    vmovsd  (%rsi,%rdi,8), %xmm2  # B[k*n + j]
    vfmadd231sd %xmm1, %xmm2, %xmm0
    addq    %rbx, %r8             # A_col_ptr += m
    addq    %rbp, %rsi            # B_row_k_base += n
    incq    %rdx
    cmpq    %rbx, %rdx
    jl      .scalar_k_loop

    # Multiply by alpha and store
    vmulsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rdi,8)

    incq    %rdi
    decq    %rcx
    jnz     .scalar_j_loop

.next_i:
    # Update for next i
    incq    %r12
    cmpq    %rbx, %r12
    jge     .done

    addq    %rbp, %r13            # B_row_i += n
    addq    %rbx, %r14            # A_col_start += m
    incq    %r14                  # A_col_start += 1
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
