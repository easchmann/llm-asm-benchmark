.section .text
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

    # Arguments (System V AMD64):
    #   RDI = m, RSI = n, XMM0 = alpha, RCX = A, R8 = B
    movq    %rdi, %rbx        # RBX = m (down-counter)
    movq    %rsi, %r12        # R12 = n
    movq    %rcx, %r14        # R14 = base address of A
    movq    %r8,  %r15        # R15 = base address of B

    # Compute strides: stride_B = n * 8, stride_A = m * 8
    leaq    (,%r12,8), %r11   # R11 = stride_B
    leaq    (,%rbx,8), %r13   # R13 = stride_A

    # n_vec = largest multiple of 4 <= n
    movq    %r12, %r8
    andq    $-4, %r8          # R8 = n_vec

    # Broadcast alpha to all four lanes of YMM0
    vbroadcastsd %xmm0, %ymm0

    # Initialize running pointers:
    #   inner_A_start = A + stride_A (first sub-diagonal element for i=0)
    #   row_i_B = B (current row of B)
    leaq    (%r14,%r13), %r9  # R9 = inner_A_start
    movq    %r15, %r10        # R10 = row_i_B

    # Outer loop over i = 0 .. m-1 (RBX counts down from m to 0)
.p2align 4
.outer_loop:
    # k_count = number of rows below current = RBX - 1
    movq    %rbx, %rdi
    decq    %rdi              # RDI = k_count (may be zero)

    # inner_B_start = row_i_B + stride_B (first row below current)
    # We will compute it as needed: leaq (%r10,%r11), %rcx

    # ---------- Vector column loop (j = 0, 4, 8, ... < n_vec) ----------
    xorq    %rsi, %rsi        # RSI = j (column index in elements)
.p2align 4
.vector_loop:
    cmpq    %r8, %rsi
    jge     .vector_loop_end

    # Load B[i][j..j+3] into YMM1
    vmovupd (%r10,%rsi,8), %ymm1

    # If there are rows below, accumulate A[k][i] * B[k][j..j+3]
    testq   %rdi, %rdi
    jle     .vector_inner_done

    # Initialize inner loop pointers and counter
    movq    %r9, %rax                 # RAX = p_A = inner_A_start
    leaq    (%r10,%r11), %rcx         # RCX = p_Bk = inner_B_start
    movq    %rdi, %rdx                # RDX = inner loop counter

.p2align 4
.inner_loop_vector:
    vbroadcastsd (%rax), %ymm2            # broadcast A[k][i]
    vmovupd      (%rcx,%rsi,8), %ymm3     # load B[k][j..j+3]
    vfmadd231pd  %ymm2, %ymm3, %ymm1      # YMM1 += YMM2 * YMM3
    addq         %r13, %rax               # advance to next row of A
    addq         %r11, %rcx               # advance to next row of B
    decq         %rdx
    jnz          .inner_loop_vector

.vector_inner_done:
    # Scale by alpha and store back
    vmulpd    %ymm0, %ymm1, %ymm1
    vmovupd   %ymm1, (%r10,%rsi,8)

    addq      $4, %rsi
    jmp       .vector_loop

.vector_loop_end:

    # ---------- Scalar tail loop (j = n_vec .. n-1) ----------
    movq    %r8, %rsi         # RSI = j = n_vec
.p2align 4
.scalar_loop:
    cmpq    %r12, %rsi
    jge     .scalar_loop_end

    # Load B[i][j] into XMM1
    vmovsd  (%r10,%rsi,8), %xmm1

    testq   %rdi, %rdi
    jle     .scalar_inner_done

    movq    %r9, %rax
    leaq    (%r10,%r11), %rcx
    movq    %rdi, %rdx

.p2align 4
.inner_loop_scalar:
    vmovsd       (%rax), %xmm2
    vmovsd       (%rcx,%rsi,8), %xmm3
    vfmadd231sd  %xmm2, %xmm3, %xmm1   # XMM1 += XMM2 * XMM3
    addq         %r13, %rax
    addq         %r11, %rcx
    decq         %rdx
    jnz          .inner_loop_scalar

.scalar_inner_done:
    vmulsd   %xmm0, %xmm1, %xmm1
    vmovsd   %xmm1, (%r10,%rsi,8)

    incq     %rsi
    jmp      .scalar_loop

.scalar_loop_end:

    # Advance to next row/column for next outer iteration
    addq    %r13, %r9         # inner_A_start += stride_A
    addq    $8, %r9           # inner_A_start += 8
    addq    %r11, %r10        # row_i_B += stride_B
    decq    %rbx
    jnz     .outer_loop

    # Clean up upper YMM state (optional but good practice)
    vzeroupper

    # Epilogue: restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size trmm, .-trmm
