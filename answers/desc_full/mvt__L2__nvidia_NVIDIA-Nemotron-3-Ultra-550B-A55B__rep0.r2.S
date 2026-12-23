.section .text
.align 16
.globl mvt
.type mvt, @function

mvt:
.cfi_startproc
    # Prologue: save callee-saved registers we use (r12, r13)
    pushq   %r12
    pushq   %r13
    .cfi_def_cfa_offset 16
    .cfi_offset %r12, -8
    .cfi_offset %r13, -16

    # Arguments (System V AMD64 ABI):
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    movq    %rdx, %r12            # save x2 in r12
    movq    %r8,  %r13            # save y_2 in r13

    # ------------------------------------------------------------
    # First loop: x1 += A * y_1
    # ------------------------------------------------------------
    movq    %rdi, %r10            # r10 = n
    movq    %r10, %r8
    andq    $-4, %r8              # r8 = n_vec = n & ~3 (for vector loop limit)
    movq    %r10, %rdi
    salq    $3, %rdi              # rdi = row_stride = n * 8
    movq    %r9,  %rax            # rax = rowA_ptr = A (current row pointer)
    xorq    %r11, %r11            # r11 = i = 0

.loop_i:
    cmpq    %r10, %r11
    jge     .end_loop_i

    # Initialize vector accumulator to zero
    vxorpd  %ymm0, %ymm0, %ymm0

    # Vectorized inner loop over j (step 4)
    xorq    %rdx, %rdx            # rdx = j = 0
    .align 16
.loop_j_vec:
    cmpq    %r8, %rdx
    jge     .end_loop_j_vec

    vmovupd (%rax,%rdx,8), %ymm1          # load 4 elements of row i
    vfmadd132pd (%rcx,%rdx,8), %ymm1, %ymm0  # ymm0 += ymm1 * y_1[j:j+4]
    addq    $4, %rdx
    jmp     .loop_j_vec
.end_loop_j_vec:

    # Horizontal sum of ymm0 -> xmm0 (sum of 4 elements)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0           # xmm0 = [low0+high0, low1+high1]
    vmovhlps %xmm0, %xmm0, %xmm1          # xmm1[63:0] = xmm0[127:64]
    vaddsd  %xmm1, %xmm0, %xmm0           # xmm0[63:0] = sum of all 4

    # Scalar remainder loop for j
    .align 4
.loop_j_scalar:
    cmpq    %r10, %rdx
    jge     .end_loop_j_scalar

    movsd   (%rax,%rdx,8), %xmm1
    mulsd   (%rcx,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    jmp     .loop_j_scalar
.end_loop_j_scalar:

    # Add accumulated dot product to x1[i]
    movsd   (%rsi,%r11,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi,%r11,8)

    # Next row
    incq    %r11
    addq    %rdi, %rax            # rowA_ptr += row_stride
    jmp     .loop_i
.end_loop_i:

    # ------------------------------------------------------------
    # Second loop: x2 += A^T * y_2
    # ------------------------------------------------------------
    movq    %r10, %rdi            # r10 = n
    salq    $3, %rdi              # rdi = row_stride = n * 8
    movq    %r9,  %rax            # rax = rowA_ptr = A (row 0)
    xorq    %r11, %r11            # r11 = j = 0

.loop_j:
    cmpq    %r10, %r11
    jge     .end_loop_j

    # Load y_2[j] and broadcast to ymm1
    vmovsd  (%r13,%r11,8), %xmm3
    vbroadcastsd %xmm3, %ymm1

    # Vectorized inner loop over i (step 4)
    xorq    %rdx, %rdx            # rdx = i = 0
    .align 16
.loop_i_vec:
    cmpq    %r8, %rdx
    jge     .end_loop_i_vec

    vmovupd (%r12,%rdx,8), %ymm2          # load x2[i:i+4]
    vfmadd132pd (%rax,%rdx,8), %ymm1, %ymm2  # ymm2 = ymm1 * rowA[i:i+4] + ymm2
    vmovupd %ymm2, (%r12,%rdx,8)          # store back to x2
    addq    $4, %rdx
    jmp     .loop_i_vec
.end_loop_i_vec:

    # Scalar remainder loop for i
    .align 4
.loop_i_scalar:
    cmpq    %r10, %rdx
    jge     .end_loop_i_scalar

    movsd   (%rax,%rdx,8), %xmm2          # load A[j][i]
    mulsd   %xmm3, %xmm2                  # xmm2 = A[j][i] * y_2[j]
    movsd   (%r12,%rdx,8), %xmm4          # load x2[i]
    addsd   %xmm2, %xmm4                  # xmm4 += xmm2
    movsd   %xmm4, (%r12,%rdx,8)          # store back to x2[i]
    incq    %rdx
    jmp     .loop_i_scalar
.end_loop_i_scalar:

    # Next column (next row of A)
    incq    %r11
    addq    %rdi, %rax            # rowA_ptr += row_stride
    jmp     .loop_j
.end_loop_j:

    # Clean up upper YMM state before returning (avoid AVX-SSE transition penalty)
    vzeroupper

    # Epilogue
    popq    %r13
    popq    %r12
    ret
.cfi_endproc

.size mvt, .-mvt
