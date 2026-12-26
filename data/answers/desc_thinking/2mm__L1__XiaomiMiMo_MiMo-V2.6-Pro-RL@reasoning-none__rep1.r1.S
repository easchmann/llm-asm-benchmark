.globl mm2
.text
mm2:
    # Arguments (System V AMD64):
    #   rdi: ni
    #   rsi: nj
    #   rdx: nk
    #   rcx: nl
    #   xmm0: alpha (double)
    #   xmm1: beta (double)
    #   r8: tmp (double*)
    #   r9: A (const double*)
    #   8(%rsp) (at entry): B
    #   16(%rsp) (at entry): C
    #   24(%rsp) (at entry): D

    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Align stack to 16 bytes (6 pushes = 48 bytes; entry rsp was 8 mod 16 due to return addr,
    # so after 48 bytes of pushes rsp is still 8 mod 16 -> add 8 bytes to align)
    subq    $8, %rsp

    # Move scalar sizes to callee-saved registers
    movq    %rdi, %r12          # r12 = ni
    movq    %rsi, %r13          # r13 = nj
    movq    %rdx, %r14          # r14 = nk
    movq    %rcx, %r15          # r15 = nl

    # Broadcast alpha and beta into ymm registers
    vbroadcastsd %xmm0, %ymm15  # ymm15 = [alpha x4]
    vbroadcastsd %xmm1, %ymm14  # ymm14 = [beta x4]

    # Fetch stack arguments (B, C, D) -- note: after 6 pushes + 8 bytes sub = 56 bytes,
    # so entry rsp+8 == current rsp+64
    movq    64(%rsp), %rbx      # rbx = B
    movq    72(%rsp), %r10      # r10 = C
    movq    80(%rsp), %r11      # r11 = D

    # Save tmp and A pointers on the stack (at 0(%rsp) and 8(%rsp)) for safe keeping
    movq    %r8, 0(%rsp)        # tmp
    movq    %r9, 8(%rsp)        # A

    # =====================================================================
    # Part 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # =====================================================================

    xorq    %rcx, %rcx          # rcx = i (row of A / tmp)
.L1_i:
    cmpq    %r12, %rcx          # if i >= ni, done
    jge     .L1_done

    # Compute row pointers for this i
    # A_row = A + i * nk * 8
    movq    %rcx, %rax
    imulq   %r14, %rax          # i * nk
    movq    8(%rsp), %rsi       # reload A base
    leaq    (%rsi, %rax, 8), %rsi   # rsi = &A[i][0]

    # tmp_row = tmp + i * nj * 8
    movq    %rcx, %rax
    imulq   %r13, %rax          # i * nj
    movq    0(%rsp), %r8        # reload tmp base
    leaq    (%r8, %rax, 8), %r8 # r8 = &tmp[i][0]

    xorq    %rdi, %rdi          # rdi = j (column of B / tmp)
.L1_j:
    cmpq    %r13, %rdi          # if j >= nj, next row
    jge     .L1_i_next

    # Check if we can process 4 columns at once
    movq    %rdi, %rax
    addq    $4, %rax
    cmpq    %r13, %rax
    jg      .L1_j_scalar        # not enough columns left -> scalar

    # ---- AVX path: process j, j+1, j+2, j+3 ----
    vxorpd  %ymm0, %ymm0, %ymm0    # acc = 0

    xorq    %rdx, %rdx          # rdx = k
.L1_k_avx:
    cmpq    %r14, %rdx
    jge     .L1_k_avx_done

    # Broadcast A[i][k] to ymm
    vbroadcastsd (%rsi, %rdx, 8), %ymm2

    # Load B[k][j..j+3] (contiguous in memory)
    # base index = k * nj + j
    movq    %rdx, %rax
    imulq   %r13, %rax          # k * nj
    addq    %rdi, %rax          # k * nj + j
    vmovupd (%rbx, %rax, 8), %ymm3

    vfmadd231pd %ymm2, %ymm3, %ymm0     # acc += A[i][k] * B[k][j..j+3]

    incq    %rdx
    jmp     .L1_k_avx
.L1_k_avx_done:

    vmulpd  %ymm15, %ymm0, %ymm0        # acc *= alpha
    vmovupd %ymm0, (%r8, %rdi, 8)       # store tmp[i][j..j+3]

    addq    $4, %rdi
    jmp     .L1_j

.L1_j_scalar:
    cmpq    %r13, %rdi
    jge     .L1_i_next

    # ---- Scalar path for remaining columns ----
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rdx, %rdx
.L1_k_scalar:
    cmpq    %r14, %rdx
    jge     .L1_k_scalar_done

    vmovsd  (%rsi, %rdx, 8), %xmm2          # A[i][k]

    movq    %rdx, %rax
    imulq   %r13, %rax
    addq    %rdi, %rax
    vmovsd  (%rbx, %rax, 8), %xmm3          # B[k][j]

    vfmadd231sd %xmm2, %xmm3, %xmm0         # acc += A[i][k] * B[k][j]

    incq    %rdx
    jmp     .L1_k_scalar
.L1_k_scalar_done:

    vmulsd  %xmm15, %xmm0, %xmm0            # acc *= alpha
    vmovsd  %xmm0, (%r8, %rdi, 8)           # store tmp[i][j]

    incq    %rdi
    jmp     .L1_j_scalar

.L1_i_next:
    incq    %rcx
    jmp     .L1_i

.L1_done:

    # =====================================================================
    # Part 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    # =====================================================================

    xorq    %rcx, %rcx          # rcx = i (row of tmp / D)
.L2_i:
    cmpq    %r12, %rcx          # if i >= ni, done
    jge     .L2_done

    # tmp_row = tmp + i * nj * 8
    movq    %rcx, %rax
    imulq   %r13, %rax
    movq    0(%rsp), %rsi       # reload tmp base
    leaq    (%rsi, %rax, 8), %rsi   # rsi = &tmp[i][0]

    # D_row = D + i * nl * 8
    movq    %rcx, %rax
    imulq   %r15, %rax
    leaq    (%r11, %rax, 8), %r8    # r8 = &D[i][0]

    xorq    %rdi, %rdi          # rdi = j (column of C / D)
.L2_j:
    cmpq    %r15, %rdi          # if j >= nl, next row
    jge     .L2_i_next

    # Check if we can process 4 columns at once
    movq    %rdi, %rax
    addq    $4, %rax
    cmpq    %r15, %rax
    jg      .L2_j_scalar

    # ---- AVX path ----
    vxorpd  %ymm0, %ymm0, %ymm0        # acc = 0

    xorq    %rdx, %rdx          # rdx = k
.L2_k_avx:
    cmpq    %r13, %rdx
    jge     .L2_k_avx_done

    # Broadcast tmp[i][k]
    vbroadcastsd (%rsi, %rdx, 8), %ymm2

    # Load C[k][j..j+3] (contiguous)
    # index = k * nl + j
    movq    %rdx, %rax
    imulq   %r15, %rax
    addq    %rdi, %rax
    vmovupd (%r10, %rax, 8), %ymm3

    vfmadd231pd %ymm2, %ymm3, %ymm0     # acc += tmp[i][k] * C[k][j..j+3]

    incq    %rdx
    jmp     .L2_k_avx
.L2_k_avx_done:

    # D[i][j..j+3] = beta * D[i][j..j+3] + acc
    vmovupd (%r8, %rdi, 8), %ymm4
    vfmadd231pd %ymm14, %ymm4, %ymm0    # Note: wait, check math below
    # We want: D = beta * D + acc  =>  ymm4 = ymm4 * ymm14 + ymm0
    # AT&T: vfmadd231pd src2, src3, dest  =>  dest = dest * src2 + src3
    #   (actually vfmadd231pd a, b, c => c = c * a + b)
    # So: vfmadd231pd %ymm14, %ymm0, %ymm4  => ymm4 = ymm4 * ymm14 + ymm0
    # Let me do it explicitly instead to be safe:
    vmulpd  %ymm14, %ymm4, %ymm4        # ymm4 = beta * D
    vaddpd  %ymm0, %ymm4, %ymm4         # ymm4 += acc

    vmovupd %ymm4, (%r8, %rdi, 8)

    addq    $4, %rdi
    jmp     .L2_j

.L2_j_scalar:
    cmpq    %r15, %rdi
    jge     .L2_i_next

    # ---- Scalar path ----
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rdx, %rdx
.L2_k_scalar:
    cmpq    %r13, %rdx
    jge     .L2_k_scalar_done

    vmovsd  (%rsi, %rdx, 8), %xmm2          # tmp[i][k]

    movq    %rdx, %rax
    imulq   %r15, %rax
    addq    %rdi, %rax
    vmovsd  (%r10, %rax, 8), %xmm3          # C[k][j]

    vfmadd231sd %xmm2, %xmm3, %xmm0         # acc += tmp[i][k] * C[k][j]

    incq    %rdx
    jmp     .L2_k_scalar
.L2_k_scalar_done:

    # D[i][j] = beta * D[i][j] + acc
    vmovsd  (%r8, %rdi, 8), %xmm4
    vmulsd  %xmm14, %xmm4, %xmm4            # beta * D
    vaddsd  %xmm0, %xmm4, %xmm4             # + acc
    vmovsd  %xmm4, (%r8, %rdi, 8)

    incq    %rdi
    jmp     .L2_j_scalar

.L2_i_next:
    incq    %rcx
    jmp     .L2_i

.L2_done:

    # Epilogue
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
