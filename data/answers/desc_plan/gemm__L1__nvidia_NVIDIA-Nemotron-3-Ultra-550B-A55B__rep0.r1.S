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

    # Prepare beta vector (2 copies in xmm2)
    movapd  %xmm1, %xmm2        # copy beta
    unpcklpd %xmm2, %xmm2       # duplicate beta to both halves of xmm2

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
    # Vector part (2 doubles per iteration)
    movq    %r13, %rcx
    shrq    $1, %rcx            # vector_count = nj / 2
    xorq    %rsi, %rsi          # byte offset = 0
    testq   %rcx, %rcx
    jz      .L_beta_rem_start
.L_beta_vec:
    movupd  (%r8,%rsi), %xmm3
    mulpd   %xmm2, %xmm3        # multiply by beta vector
    movupd  %xmm3, (%r8,%rsi)
    addq    $16, %rsi
    decq    %rcx
    jnz     .L_beta_vec

    # Remainder part (1 double if nj odd)
.L_beta_rem_start:
    testq   $1, %r13
    jz      .L_beta_done
    movsd   (%r8,%rsi), %xmm3
    mulsd   %xmm1, %xmm3        # multiply by beta scalar
    movsd   %xmm3, (%r8,%rsi)

.L_beta_done:
    # --- Inner loop over k (rdx = k) ---
    xorq    %rdx, %rdx
.L_inner:
    cmpq    %r14, %rdx
    jge     .L_inner_end

    # Load a_ik and compute factor = alpha * a_ik
    movsd   (%r9,%rdx,8), %xmm3
    mulsd   %xmm0, %xmm3        # xmm3 = alpha * a_ik (scalar factor)
    # Duplicate factor to xmm4 for vector operations
    movapd  %xmm3, %xmm4
    unpcklpd %xmm4, %xmm4       # xmm4 = [factor, factor]

    # B_row_k = B_base + k * stride_B
    imulq   %r10, %rdx, %rax
    addq    %rbp, %rax

    # Vector part over j (2 doubles per iteration)
    movq    %r13, %rcx
    shrq    $1, %rcx            # vector_count = nj / 2
    xorq    %rsi, %rsi
    testq   %rcx, %rcx
    jz      .L_inner_rem_start
.L_inner_vec:
    movupd  (%rax,%rsi), %xmm5      # load B[k][j:j+2]
    mulpd   %xmm4, %xmm5            # factor * B
    addpd   (%r8,%rsi), %xmm5       # + C[i][j:j+2]
    movupd  %xmm5, (%r8,%rsi)       # store back
    addq    $16, %rsi
    decq    %rcx
    jnz     .L_inner_vec

    # Remainder part over j (1 double if nj odd)
.L_inner_rem_start:
    testq   $1, %r13
    jz      .L_inner_rem_done
    movsd   (%rax,%rsi), %xmm5      # B element
    mulsd   %xmm3, %xmm5            # factor * B (xmm3 = scalar factor)
    addsd   (%r8,%rsi), %xmm5       # + C
    movsd   %xmm5, (%r8,%rsi)

.L_inner_rem_done:
    incq    %rdx
    jmp     .L_inner

.L_inner_end:
    incq    %rdi
    jmp     .L_outer

.L_outer_end:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
