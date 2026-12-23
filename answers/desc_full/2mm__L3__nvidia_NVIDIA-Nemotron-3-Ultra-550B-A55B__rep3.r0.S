# mm2.s - Matrix multiplication: D = beta*D + alpha*(A*B)*C
# Using AVX2 (256-bit) for double precision.
# System V AMD64 ABI, GNU assembler, AT&T syntax.

.section .text
.globl mm2
.type mm2, @function
mm2:
    # ------------------------------------------------------------
    # Prologue: load stack arguments, save callee-saved registers,
    #           save tmp and C on stack, load D.
    # ------------------------------------------------------------
    movq    8(%rsp), %r10          # B (7th integer arg)
    movq    16(%rsp), %r11         # C (8th integer arg)

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    pushq   %r8                    # save tmp (7th arg in r8)
    pushq   %r11                   # save C

    movq    88(%rsp), %r12         # D (9th integer arg, now at 88(%rsp))

    # ------------------------------------------------------------
    # Register assignment for sizes and strides
    # ------------------------------------------------------------
    movq    %rdx, %rbx             # nk  -> rbx (callee-saved)
    movq    %rcx, %rbp             # nl  -> rbp (callee-saved)
    # ni in %rdi, nj in %rsi (caller-saved, keep)

    movq    %rbx, %r14
    salq    $3, %r14               # r14 = nk*8  (nk8)
    movq    %rsi, %r15
    salq    $3, %r15               # r15 = nj*8  (nj8)

    # Broadcast alpha and beta to full YMM registers
    vbroadcastsd %xmm0, %ymm0      # ymm0 = alpha (4 lanes)
    vbroadcastsd %xmm1, %ymm1      # ymm1 = beta  (4 lanes)

    # ------------------------------------------------------------
    # Part 1: tmp = alpha * A * B
    #   A: ni x nk (r9), B: nk x nj (r10), tmp: ni x nj (r8 from stack)
    # ------------------------------------------------------------
    movq    8(%rsp), %r8           # reload tmp
    movq    %r9, %rdx              # A_row = A
    movq    %r8, %rcx              # tmp_row = tmp
    movq    %rsi, %r9              # r9 = nj (element count)
    xorq    %r13, %r13             # i = 0

.L_i_loop1:
    cmpq    %rdi, %r13
    jge     .L_part1_done

    xorq    %rax, %rax             # j_chunk = 0

.L_j_chunk_loop1:
    # Check if at least 4 elements remain in this row
    leaq    3(%rax), %r11
    cmpq    %r9, %r11
    jg      .L_vector_done1

    vxorpd  %ymm2, %ymm2, %ymm2    # acc = 0

    leaq    (%r10, %rax, 8), %r8   # B_row_base = B + j_chunk*8
    movq    %r8, %r11              # B_row = B_row_base
    xorq    %rsi, %rsi             # k = 0

.L_k_loop1:
    cmpq    %rbx, %rsi
    jge     .L_k_loop1_end

    vbroadcastsd (%rdx, %rsi, 8), %ymm3   # broadcast A[i,k]
    vmovupd      (%r11), %ymm4            # load B[k, j_chunk:j_chunk+3]
    vfmadd231pd  %ymm3, %ymm4, %ymm2      # acc += A[i,k] * B[k, j_chunk:j_chunk+3]

    addq    %r15, %r11              # B_row += nj8
    incq    %rsi
    jmp     .L_k_loop1

.L_k_loop1_end:
    vmulpd  %ymm0, %ymm2, %ymm2     # acc *= alpha
    vmovupd %ymm2, (%rcx, %rax, 8)  # store to tmp[i, j_chunk:j_chunk+3]

    addq    $4, %rax
    jmp     .L_j_chunk_loop1

.L_vector_done1:
    # Scalar remainder for the last 1..3 columns
    movq    %rax, %rsi              # j = j_chunk

.L_scalar_j_loop1:
    cmpq    %r9, %rsi
    jge     .L_scalar_j_done1

    vxorpd  %xmm3, %xmm3, %xmm3     # acc = 0
    leaq    (%r10, %rsi, 8), %r11   # B_ptr = B + j*8
    xorq    %r8, %r8                # k = 0

.L_scalar_k_loop1:
    cmpq    %rbx, %r8
    jge     .L_scalar_k_done1

    vmovsd  (%rdx, %r8, 8), %xmm4   # A[i,k]
    vmovsd  (%r11), %xmm5           # B[k,j]
    vfmadd231sd %xmm4, %xmm5, %xmm3 # acc += A[i,k] * B[k,j]
    addq    %r15, %r11              # B_ptr += nj8
    incq    %r8
    jmp     .L_scalar_k_loop1

.L_scalar_k_done1:
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx, %rsi, 8)  # tmp[i,j] = acc

    incq    %rsi
    jmp     .L_scalar_j_loop1

.L_scalar_j_done1:
    addq    %r14, %rdx              # A_row += nk8
    addq    %r15, %rcx              # tmp_row += nj8
    incq    %r13                    # i++
    jmp     .L_i_loop1

.L_part1_done:

    # ------------------------------------------------------------
    # Part 2: D = beta*D + tmp*C
    #   tmp: ni x nj (r8 from stack), C: nj x nl (r11 from stack), D: ni x nl (r12)
    # ------------------------------------------------------------
    movq    8(%rsp), %r8           # reload tmp
    movq    0(%rsp), %r11          # reload C

    movq    %rbp, %r10
    salq    $3, %r10               # r10 = nl*8 (nl8)

    movq    %r8, %rdx              # tmp_row = tmp
    movq    %r12, %rcx             # D_row = D
    xorq    %r13, %r13             # i = 0

.L_i_loop2:
    cmpq    %rdi, %r13
    jge     .L_part2_done

    xorq    %rax, %rax             # l_chunk = 0

.L_l_chunk_loop2:
    leaq    3(%rax), %rsi
    cmpq    %rbp, %rsi
    jg      .L_l_vector_done2

    vxorpd  %ymm2, %ymm2, %ymm2    # acc = 0

    leaq    (%r11, %rax, 8), %r8   # C_ptr = C + l_chunk*8
    xorq    %rsi, %rsi             # j = 0

.L_j_loop2:
    cmpq    %r9, %rsi
    jge     .L_j_loop2_end

    vbroadcastsd (%rdx, %rsi, 8), %ymm3   # broadcast tmp[i,j]
    vmovupd      (%r8), %ymm4             # load C[j, l_chunk:l_chunk+3]
    vfmadd231pd  %ymm3, %ymm4, %ymm2      # acc += tmp[i,j] * C[j, l_chunk:l_chunk+3]

    addq    %r10, %r8               # C_ptr += nl8
    incq    %rsi
    jmp     .L_j_loop2

.L_j_loop2_end:
    vmovupd (%rcx, %rax, 8), %ymm3  # load D[i, l_chunk:l_chunk+3]
    vmulpd  %ymm1, %ymm3, %ymm3     # D *= beta
    vaddpd  %ymm2, %ymm3, %ymm3     # D += acc
    vmovupd %ymm3, (%rcx, %rax, 8)  # store back

    addq    $4, %rax
    jmp     .L_l_chunk_loop2

.L_l_vector_done2:
    # Scalar remainder for the last 1..3 columns of D
    movq    %rax, %rsi              # l = l_chunk

.L_scalar_l_loop2:
    cmpq    %rbp, %rsi
    jge     .L_scalar_l_done2

    vxorpd  %xmm3, %xmm3, %xmm3     # acc = 0
    leaq    (%r11, %rsi, 8), %r8    # C_ptr = C + l*8
    xorq    %rax, %rax              # j = 0

.L_scalar_j_loop2:
    cmpq    %r9, %rax
    jge     .L_scalar_j_done2

    vmovsd  (%rdx, %rax, 8), %xmm4  # tmp[i,j]
    vmovsd  (%r8), %xmm5            # C[j,l]
    vfmadd231sd %xmm4, %xmm5, %xmm3 # acc += tmp[i,j] * C[j,l]
    addq    %r10, %r8               # C_ptr += nl8
    incq    %rax
    jmp     .L_scalar_j_loop2

.L_scalar_j_done2:
    vmovsd  (%rcx, %rsi, 8), %xmm4  # D[i,l]
    vmulsd  %xmm1, %xmm4, %xmm4     # D *= beta
    vaddsd  %xmm3, %xmm4, %xmm4     # D += acc
    vmovsd  %xmm4, (%rcx, %rsi, 8)  # store back

    incq    %rsi
    jmp     .L_scalar_l_loop2

.L_scalar_l_done2:
    addq    %r15, %rdx              # tmp_row += nj8
    addq    %r10, %rcx              # D_row += nl8
    incq    %r13                    # i++
    jmp     .L_i_loop2

.L_part2_done:

    # ------------------------------------------------------------
    # Epilogue: restore stack and return
    # ------------------------------------------------------------
    popq    %rax                    # discard saved C
    popq    %rax                    # discard saved tmp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
