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

    # Outer loop over rows i = m-1 .. 0
    movq    %r12, %r8
    decq    %r8                 # i = m-1

.L_outer_loop:
    # If i < 0, exit
    cmpq    $0, %r8
    jl      .L_done

    # Compute pointer to B row i: %r10 = B + i * (n*8)
    movq    %r8, %r10
    imulq   %rax, %r10          # i * (n*8)
    addq    %r15, %r10          # B_i

    # Compute number of k iterations: m - i - 1
    movq    %r12, %r9
    subq    %r8, %r9
    decq    %r9                 # k_max = m - i - 1

    # If k_max <= 0, skip inner loop entirely
    cmpq    $0, %r9
    jle     .L_no_inner

    # ========== MAIN VECTOR loop over columns (4 at a time) ==========
    # j = 0; if n >= 4, process blocks of 4
    xorl    %r11d, %r11d        # j = 0 (use r11 as column index)
    movq    %r13, %rcx          # remaining columns count

.L_vector_loop:
    cmpq    $4, %rcx
    jl      .L_vector_done

    # Load B[i][j..j+3] into %ymm0
    vmovupd (%r10,%r11,8), %ymm0

    # Multiply by alpha (broadcast from %xmm5)
    vbroadcastsd %xmm5, %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0

    # Inner loop over k = i+1 .. m-1
    movq    %r8, %rdi           # k = i
    incq    %rdi                # k = i+1

.L_inner_k:
    cmpq    %r12, %rdi          # while k < m
    jge     .L_inner_done

    # Compute factor = alpha * A[k*m + i]
    movq    %rdi, %rsi
    imulq   %rbx, %rsi          # k * (m*8)
    addq    %r8, %rsi           # + i (in elements), but rsi is byte offset now
    # Actually careful: we want A[k][i], offset = (k*m + i)*8.
    # rsi currently = k*(m*8) + i*? no, we added i (byte offset) not i*8.
    # Let's recompute cleanly:
    # byte offset = (k*m + i)*8 = k*m*8 + i*8.
    # We already have k*m*8 in rsi (after imulq %rbx).
    # Need to add i*8.
    movq    %r8, %rdx
    shlq    $3, %rdx            # i*8
    addq    %rdx, %rsi          # now rsi = k*m*8 + i*8
    # Load A[k*m + i] scalar
    movsd   (%r14,%rsi), %xmm2
    mulsd   %xmm5, %xmm2        # factor = alpha * A[k][i]

    # Broadcast factor to %ymm2
    vbroadcastsd %xmm2, %ymm2

    # Load B[k][j..j+3] into %ymm3
    movq    %rdi, %rax2         # use rax as temporary (but rax holds n*8; we'll save it)
    # Oh careful: %rax holds n*8, we need it later. Save to stack or use another reg.
    # Let's use %r9 as temp? But r9 holds k_max. Use %rsi as temp? We need it later.
    # Better: compute pointer to B[k] row.
    movq    %rdi, %rsi
    imulq   %rax, %rsi          # k * (n*8)  -- but rax is n*8, good
    addq    %r15, %rsi          # B_k base
    addq    %r11, %rsi          # + j (but r11 is byte offset because we use it as index in vmovupd)
    # Actually r11 is column index in elements, but vmovupd uses byte offset. We used (%r10,%r11,8) so %r11 is index scaled by 8.
    # So rsi should be byte offset: k*(n*8) + (j*8). We already added r11 (which is j*8) – correct.
    vmovupd (%rsi), %ymm3

    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    incq    %rdi                # k++
    jmp     .L_inner_k

.L_inner_done:
    # Store result for this block
    vmovupd %ymm0, (%r10,%r11,8)

    # Advance to next 4 columns
    addq    $4, %r11
    subq    $4, %rcx
    jmp     .L_vector_loop

.L_vector_done:

    # ========== SCALAR remainder (0..3 columns) ==========
    # Now handle remainder columns using scalar doubles.
    # j = r11 (current column index), remaining = rcx
    cmpq    $0, %rcx
    je      .L_row_done

.L_scalar_remainder:
    # For each remaining column, compute scalar value
    # load B[i][j] into xmm0
    movq    %r10, %rsi
    addq    %r11, %rsi          # B_i + j (j is byte offset already because r11 is scaled)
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
    movq    %r8, %rsi2
    shlq    $3, %rsi2           # i*8
    addq    %rsi2, %rdx         # k*m*8 + i*8
    movsd   (%r14,%rdx), %xmm1
    mulsd   %xmm5, %xmm1        # factor

    # load B[k][j]
    movq    %rdi, %rsi
    imulq   %rax, %rsi          # k*n*8
    addq    %r15, %rsi
    addq    %r11, %rsi          # + j*8 (r11 is byte offset)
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

    incq    %r11
    decq    %rcx
    jnz     .L_scalar_remainder

.L_row_done:
    jmp     .L_row_continue

.L_no_inner:
    # No inner loop: just multiply B[i][] by alpha (vectorized)
    # Handle vector part
    xorl    %r11d, %r11d
    movq    %r13, %rcx

.L_noinner_vec:
    cmpq    $4, %rcx
    jl      .L_noinner_vec_done

    vmovupd (%r10,%r11,8), %ymm0
    vbroadcastsd %xmm5, %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%r11,8)

    addq    $4, %r11
    subq    $4, %rcx
    jmp     .L_noinner_vec

.L_noinner_vec_done:
    # scalar remainder
    cmpq    $0, %rcx
    je      .L_row_continue

.L_noinner_scalar:
    movq    %r10, %rsi
    addq    %r11, %rsi
    movsd   (%rsi), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, (%rsi)
    incq    %r11
    decq    %rcx
    jnz     .L_noinner_scalar

.L_row_continue:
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
