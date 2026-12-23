/*
 * trmm: B = alpha * A^T * B
 * A is m x m unit lower triangular (diagonal=1, strictly lower stored)
 * B is m x n (overwritten)
 * Row-major layout.
 */
.section .text
.align 16
.globl trmm
.type trmm, @function

trmm:
    /* ---------- Prologue: save callee‑saved registers & align stack ---------- */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp               # 5*8 + 24 = 64 bytes, 16‑byte aligned

    /* ---------- Store alpha and broadcast to ymm4 --------------------------- */
    vmovsd  %xmm0, (%rsp)           # spill alpha at [rsp]
    vbroadcastsd (%rsp), %ymm4      # ymm4 = [alpha, alpha, alpha, alpha]

    /* ---------- Move arguments to callee‑saved registers -------------------- */
    movq    %rdi, %r12              # r12 = m
    movq    %rsi, %r13              # r13 = n
    movq    %rdx, %r14              # r14 = A
    movq    %rcx, %r15              # r15 = B

    /* ---------- Pre‑compute constant strides (bytes) ------------------------ */
    leaq    (%r13,%r13,1), %r10     # r10 = n*2
    leaq    (%r10,%r10,1), %r10     # r10 = n*4
    addq    %r10, %r10              # r10 = n*8  (B_row_stride)
    leaq    (%r12,%r12,1), %r11     # r11 = m*2
    leaq    (%r11,%r11,1), %r11     # r11 = m*4
    addq    %r11, %r11              # r11 = m*8  (A_row_stride)

    /* vector_limit = n & ~3 (in elements) */
    movq    %r13, %rsi
    andq    $-4, %rsi               # rsi = vector_limit

    xorq    %rbx, %rbx              # rbx = i = 0

/* ============================ OUTER LOOP (i) =============================== */
.outer_loop:
    /* B_i_base = B + i * B_row_stride */
    movq    %rbx, %r8
    imulq   %r10, %r8
    addq    %r15, %r8               # r8 = B_i_base

    /* A_col_i_base = A + i*8 */
    leaq    (%r14,%rbx,8), %r9      # r9 = A_col_i_base

    /* Precompute start pointers for inner k-loop (k = i+1) */
    movq    %rbx, %rax
    incq    %rax
    imulq   %r11, %rax
    addq    %r9, %rax               # rax = A_col_i_base + (i+1)*A_row_stride
    movq    %rax, 8(%rsp)           # store A_k_i_start

    movq    %rbx, %rcx
    incq    %rcx
    imulq   %r10, %rcx
    addq    %r15, %rcx              # rcx = B + (i+1)*B_row_stride
    movq    %rcx, 16(%rsp)          # store B_k_base_start

    /* k_count = m - i - 1 */
    movq    %r12, %rdi
    subq    %rbx, %rdi
    decq    %rdi                    # rdi = k_count

    /* ---------- Vector loop over j (step 4) --------------------------------- */
    xorq    %rdx, %rdx              # rdx = j = 0

.vector_loop:
    cmpq    %rsi, %rdx
    jae     .vector_done

    /* Load B[i][j:j+3] into ymm0 */
    vmovupd (%r8,%rdx,8), %ymm0

    /* Inner loop over k = i+1 .. m-1 */
    testq   %rdi, %rdi
    jle     .k_loop_done_vector

    movq    8(%rsp), %rax           # A_ptr = A_k_i_start
    movq    16(%rsp), %rcx          # B_k_base_start
    leaq    (%rcx,%rdx,8), %rcx     # B_ptr = B_k_base_start + j*8

.k_loop_vector:
    vbroadcastsd (%rax), %ymm1      # ymm1 = A[k][i]
    vmovupd (%rcx), %ymm2           # ymm2 = B[k][j:j+3]
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    %r11, %rax              # next row of A
    addq    %r10, %rcx              # next row of B
    decq    %rdi
    jne     .k_loop_vector

.k_loop_done_vector:
    /* Scale by alpha */
    vmulpd  %ymm4, %ymm0, %ymm0

    /* Store result */
    vmovupd %ymm0, (%r8,%rdx,8)

    addq    $4, %rdx                # j += 4
    jmp     .vector_loop

.vector_done:
    /* ---------- Remainder scalar loop (j = vector_limit .. n-1) ------------- */
    movq    %rsi, %rdx              # rdx = j = vector_limit

.scalar_loop:
    cmpq    %r13, %rdx
    jae     .scalar_done

    /* Load B[i][j] */
    vmovsd  (%r8,%rdx,8), %xmm0

    /* Inner k loop (scalar) */
    testq   %rdi, %rdi              # reuse k_count from vector part (but rdi was modified)
    /* We need to recompute k_count because rdi was decremented to 0 in vector loop.
       Better to recompute or save k_count. Let's recompute. */
    movq    %r12, %rdi
    subq    %rbx, %rdi
    decq    %rdi                    # rdi = k_count
    jle     .k_loop_done_scalar

    movq    8(%rsp), %rax           # A_ptr = A_k_i_start
    movq    16(%rsp), %rcx          # B_k_base_start
    leaq    (%rcx,%rdx,8), %rcx     # B_ptr = B_k_base_start + j*8

.k_loop_scalar:
    vmovsd  (%rax), %xmm1           # xmm1 = A[k][i]
    vmovsd  (%rcx), %xmm2           # xmm2 = B[k][j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq    %r11, %rax
    addq    %r10, %rcx
    decq    %rdi
    jne     .k_loop_scalar

.k_loop_done_scalar:
    /* Scale by alpha */
    mulsd   (%rsp), %xmm0

    /* Store */
    vmovsd  %xmm0, (%r8,%rdx,8)

    incq    %rdx
    jmp     .scalar_loop

.scalar_done:
    /* ---------- Next i ------------------------------------------------------ */
    incq    %rbx
    cmpq    %r12, %rbx
    jb      .outer_loop

/* ============================== EPILOGUE =================================== */
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
