    .text
    .globl  trmm
    .type   trmm, @function

trmm:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Preserve arguments in callee-saved registers
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # Keep alpha in %xmm5 for later use
    movsd   %xmm0, %xmm5

    # Compute strides (bytes)
    movq    %r13, %rax          # n
    shlq    $3, %rax            # n*8  -> B row stride
    movq    %r12, %rbx          # m
    shlq    $3, %rbx            # m*8  -> A row stride

    # Outer loop over rows i = m-1 down to 0 (descending!)
    movq    %r12, %r8
    decq    %r8                 # i = m-1

.L_outer_loop:
    cmpq    $0, %r8
    jl      .L_done             # if i < 0, exit

    # Compute pointer to B row i: %r10 = B + i * (n*8)
    movq    %r8, %r10
    imulq   %rax, %r10          # i * (n*8)
    addq    %r15, %r10          # B_i

    # ========== MAIN VECTOR loop over columns (4 at a time) ==========
    # j = 0 (use r11 as byte offset)
    xorl    %r11d, %r11d        # j = 0 (byte offset)
    movq    %r13, %rcx          # remaining columns count

.L_vector_loop:
    cmpq    $4, %rcx
    jl      .L_vector_done

    # Load B[i][j..j+3] into %ymm0 and multiply by alpha
    vmovupd (%r10,%r11,8), %ymm0
    vbroadcastsd %xmm5, %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0

    # Inner loop over k = i+1 .. m-1
    movq    %r8, %rdi
    incq    %rdi                # k = i+1

.L_inner_k:
    cmpq    %r12, %rdi
    jge     .L_inner_done

    # Compute factor = alpha * A[k*m + i]
    movq    %rdi, %rsi
    imulq   %rbx, %rsi          # k * (m*8)
    movq    %r8, %rdx
    shlq    $3, %rdx            # i*8
    addq    %rdx, %rsi          # rsi = k*m*8 + i*8
    movsd   (%r14,%rsi), %xmm2
    mulsd   %xmm5, %xmm2        # factor = alpha * A[k][i]

    # Broadcast factor to %ymm2
    vbroadcastsd %xmm2, %ymm2

    # Load B[k][j..j+3] into %ymm3
    movq    %rdi, %rsi
    imulq   %rax, %rsi          # k * (n*8)
    addq    %r15, %rsi          # + B
    addq    %r11, %rsi          # + j*8
    vmovupd (%rsi), %ymm3

    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    incq    %rdi                # k++
    jmp     .L_inner_k

.L_inner_done:
    # Store result for this block
    vmovupd %ymm0, (%r10,%r11,8)

    # Advance to next 4 columns
    addq    $4, %r11           # advance j by 4 (byte offset += 4*8)
    subq    $4, %rcx
    jmp     .L_vector_loop

.L_vector_done:

    # ========== SCALAR remainder (0..3 columns) ==========
    cmpq    $0, %rcx
    je      .L_row_done

.L_scalar_remainder:
    # For each remaining column (use r11 as byte offset)
    movq    %r10, %rsi
    addq    %r11, %rsi          # B_i + j*8
    movsd   (%rsi), %xmm0
    mulsd   %xmm5, %xmm0        # temp = alpha * B[i][j]

    # k loop from i+1 to m-1
    movq    %r8, %rdi
    incq    %rdi                # k = i+1

.L_rem_k:
    cmpq    %r12, %rdi
    jge     .L_rem_done

    # compute factor = alpha * A[k*m + i]
    movq    %rdi, %rdx
    imulq   %rbx, %rdx          # k*m*8
    movq    %r8, %rsi
    shlq    $3, %rsi            # i*8
    addq    %rsi, %rdx          # k*m*8 + i*8
    movsd   (%r14,%rdx), %xmm1
    mulsd   %xmm5, %xmm1        # factor

    # load B[k][j]
    movq    %rdi, %rsi
    imulq   %rax, %rsi          # k*n*8
    addq    %r15, %rsi
    addq    %r11, %rsi          # + j*8
    movsd   (%rsi), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    incq    %rdi
    jmp     .L_rem_k

.L_rem_done:
    # store result
    movq    %r10, %rsi
    addq    %r11, %rsi
    movsd   %xmm0, (%rsi)

    addq    $8, %r11            # advance j by 1 (byte offset)
    decq    %rcx
    jnz     .L_scalar_remainder

.L_row_done:
    # Move to next row (descending)
    decq    %r8
    jmp     .L_outer_loop

.L_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   trmm, .-trmm
