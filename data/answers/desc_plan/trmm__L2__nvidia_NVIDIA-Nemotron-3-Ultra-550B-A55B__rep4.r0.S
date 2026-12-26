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
    subq    $8, %rsp                # 5*8 + 8 = 48 bytes, 16‑byte aligned

    /* ---------- Store alpha and broadcast to ymm4 --------------------------- */
    vmovsd  %xmm0, (%rsp)           # spill alpha
    vbroadcastsd (%rsp), %ymm4      # ymm4 = [alpha, alpha, alpha, alpha]

    /* ---------- Move arguments to callee‑saved registers -------------------- */
    movq    %rdi, %r12              # r12 = m
    movq    %rsi, %r13              # r13 = n
    movq    %rdx, %r14              # r14 = A
    movq    %rcx, %r15              # r15 = B

    /* ---------- Pre‑compute constant strides -------------------------------- */
    leaq    (%r13,%r13,1), %r10     # r10 = n*2
    leaq    (%r10,%r10,1), %r10     # r10 = n*4
    addq    %r10, %r10              # r10 = n*8  (B_row_stride in bytes)
    leaq    (%r12,%r12,1), %r11     # r11 = m*2
    leaq    (%r11,%r11,1), %r11     # r11 = m*4
    addq    %r11, %r11              # r11 = m*8  (A_row_stride in bytes)

    /* vector_limit = n & ~3 (in elements) */
    movq    %r13, %rsi
    andq    $-4, %rsi               # rsi = vector_limit

    xorq    %rbx, %rbx              # rbx = i = 0

/* ============================ OUTER LOOP (i) =============================== */
.outer_loop:
    /* B_i_base = B + i * n*8 */
    leaq    (%r15,%rbx,8), %rax     # rax = B + i*8
    leaq    (%r15,%rbx,4), %rdx     # rdx = B + i*4*8? No, better: r8 = B + i * (n*8)
    /* Actually: B_i_base = B + i * (n*8). r10 = n*8. */
    leaq    (%r15,%rbx,%r10), %r8   # r8 = B + i * n*8  (B_i_base)

    /* A_col_i_base = A + i*8 */
    leaq    (%r14,%rbx,8), %r9      # r9 = A + i*8

    /* ---------- Vector loop over j (step 4) --------------------------------- */
    xorq    %rdx, %rdx              # rdx = j = 0

.vector_loop:
    cmpq    %rsi, %rdx
    jae     .vector_done

    /* Load B[i][j:j+3] into ymm0 */
    vmovupd (%r8,%rdx,8), %ymm0

    /* Inner loop over k = i+1 .. m-1 */
    leaq    1(%rbx), %rdi           # rdi = k = i+1

.k_loop:
    cmpq    %r12, %rdi
    jae     .k_loop_done

    /* Broadcast A[k][i] */
    vbroadcastsd (%r9,%rdi,%r11), %ymm1   # ymm1 = A[k][i]

    /* Load B[k][j:j+3] */
    vmovupd (%r15,%rdi,%r10,%rdx,8), %ymm2 # ymm2 = B[k][j:j+3]

    /* Multiply‑accumulate */
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    incq    %rdi
    jmp     .k_loop

.k_loop_done:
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
    leaq    1(%rbx), %rdi           # rdi = k = i+1

.k_loop_scalar:
    cmpq    %r12, %rdi
    jae     .k_loop_scalar_done

    vmovsd  (%r9,%rdi,%r11), %xmm1      # xmm1 = A[k][i]
    vmovsd  (%r15,%rdi,%r10,%rdx,8), %xmm2 # xmm2 = B[k][j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdi
    jmp     .k_loop_scalar

.k_loop_scalar_done:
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
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
