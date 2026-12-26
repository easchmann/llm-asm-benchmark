.section .text
.globl gemm
.type gemm, @function
gemm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to assigned callee-saved registers
    # rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B, xmm0=alpha, xmm1=beta
    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r15          # C base
    movq    %r8,  %rbx          # A base
    movq    %r9,  %rbp          # B base
    # xmm0 = alpha, xmm1 = beta already in place

    # Compute strides (bytes)
    imulq   $8, %r13, %r10      # stride_C = nj * 8 (also stride_B)
    imulq   $8, %r14, %r11      # stride_A = nk * 8

    # Broadcast beta to ymm0 for vector scaling
    vbroadcastsd %xmm1, %ymm0

    # Outer loop over i (rdi = i)
    xorq    %rdi, %rdi
.L_outer:
    cmpq    %r12, %rdi
    jge     .L_outer_end

    # C_row_i = C_base + i * stride_C
    imulq   %r10, %rdi, %r8
    addq    %r15, %r8
    # A_row_i = A_base + i * stride_A
    imulq   %r11, %rdi, %r9
    addq    %rbx, %r9

    # --- Scale C_row_i by beta ---
    # Vector part (4 doubles per iteration)
    movq    %r13, %rcx
    shrq    $2, %rcx            # vector_count = nj / 4
    xorq    %rsi, %rsi          # byte offset = 0
    testq   %rcx, %rcx
    jz      .L_beta_rem_start
.L_beta_vec:
    vmovupd (%r8,%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rsi)
    addq    $32, %rsi
    decq    %rcx
    jnz     .L_beta_vec

    # Remainder part (1-3 doubles)
.L_beta_rem_start:
    movq    %r13, %rdx
    andq    $3, %rdx            # remainder = nj % 4
    testq   %rdx, %rdx
    jz      .L_beta_done
.L_beta_rem:
    movsd   (%r8,%rsi), %xmm2
    mulsd   %xmm1, %xmm2        # xmm1 = beta (scalar)
    movsd   %xmm2, (%r8,%rsi)
    addq    $8, %rsi
    decq    %rdx
    jnz     .L_beta_rem

.L_beta_done:
    # --- Inner loop over k (rdx = k) ---
    xorq    %rdx, %rdx
.L_inner:
    cmpq    %r14, %rdx
    jge     .L_inner_end

    # Load a_ik and compute factor = alpha * a_ik
    movsd   (%r9,%rdx,8), %xmm2
    mulsd   %xmm0, %xmm2        # xmm2 = alpha * a_ik
    vbroadcastsd %xmm2, %ymm1   # ymm1 = broadcast factor

    # B_row_k = B_base + k * stride_B
    imulq   %r10, %rdx, %rax
    addq    %rbp, %rax

    # Vector part over j
    movq    %r13, %rcx
    shrq    $2, %rcx            # vector_count = nj / 4
    xorq    %rsi, %rsi
    testq   %rcx, %rcx
    jz      .L_inner_rem_start
.L_inner_vec:
    vmovupd (%rax,%rsi), %ymm2      # load B[k][j:j+4]
    vmulpd  %ymm1, %ymm2, %ymm2     # factor * B
    vaddpd  (%r8,%rsi), %ymm2, %ymm2# + C[i][j:j+4]
    vmovupd %ymm2, (%r8,%rsi)       # store back
    addq    $32, %rsi
    decq    %rcx
    jnz     .L_inner_vec

    # Remainder part over j
.L_inner_rem_start:
    movq    %r13, %rcx
    andq    $3, %rcx            # remainder = nj % 4
    testq   %rcx, %rcx
    jz      .L_inner_rem_done
.L_inner_rem:
    movsd   (%rax,%rsi), %xmm3      # B element
    mulsd   %xmm2, %xmm3            # factor * B (xmm2 = scalar factor)
    addsd   (%r8,%rsi), %xmm3       # + C
    movsd   %xmm3, (%r8,%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .L_inner_rem

.L_inner_rem_done:
    incq    %rdx
    jmp     .L_inner

.L_inner_end:
    incq    %rdi
    jmp     .L_outer

.L_outer_end:
    vzeroupper
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
