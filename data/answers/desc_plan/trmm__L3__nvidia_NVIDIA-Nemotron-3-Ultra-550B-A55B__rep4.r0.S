.section .text
.globl trmm
.type trmm, @function

trmm:
    # Prologue: save callee-saved registers
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignment:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    # r10 = stride_A (m*8), r11 = stride_B (n*8)
    # r12 = ptr_A_start (A + i*8 + (i+1)*stride_A)
    # r13 = end_A (A + i*8 + m*stride_A)
    # r14 = base_B_row_i (B + i*stride_B)
    # r15 = n_minus_4 (n - 4)
    # r8  = i (outer loop index)
    # r9  = j (column index, step 4)
    # rax = running ptr_A in inner loop
    # rcx = running ptr_B in inner loop
    # ymm0 = broadcast alpha (4 doubles)
    # xmm0 = alpha (for scalar tail)

    # Compute strides
    leaq    (,%rdi,8), %r10          # stride_A = m * 8
    leaq    (,%rsi,8), %r11          # stride_B = n * 8

    # n_minus_4 = n - 4 (signed, works for n<4 because then n-4 < 0)
    movq    %rsi, %r15
    subq    $4, %r15

    # Broadcast alpha to ymm0
    vbroadcastsd %xmm0, %ymm0

    # Initialize running pointers for i = 0
    # ptr_A_start = A + stride_A
    leaq    (%rdx,%r10), %r12
    # end_A = A + m * stride_A
    movq    %r10, %rax
    imulq   %rdi, %rax               # rax = m * stride_A
    leaq    (%rdx,%rax), %r13        # end_A
    # base_B_row_i = B
    movq    %rcx, %r14

    # i = 0
    xorq    %r8, %r8

loop_i:
    cmpq    %rdi, %r8                # if i >= m, exit
    jge     end_i

    # Vector loop over j (step 4)
    xorq    %r9, %r9                 # j = 0
loop_j_vec:
    cmpq    %r15, %r9                # if j > n-4, go to scalar tail
    jg      loop_j_scalar

    # Load B[i][j:j+4] into accumulator ymm1
    vmovupd (%r14,%r9,8), %ymm1

    # Initialize inner loop pointers
    movq    %r12, %rax               # ptr_A = ptr_A_start
    leaq    (%r14,%r11), %rcx        # ptr_B = base_B_row_i + stride_B
    leaq    (%rcx,%r9,8), %rcx       # ptr_B += j*8

    # Inner loop over k (k = i+1 .. m-1)
loop_k:
    cmpq    %r13, %rax               # while ptr_A < end_A
    jge     end_k

    # Load A[k][i] (scalar) and broadcast to ymm3
    vbroadcastsd (%rax), %ymm3
    # Load B[k][j:j+4] into ymm2
    vmovupd (%rcx), %ymm2
    # FMA: ymm1 = ymm3 * ymm2 + ymm1
    vfmadd132pd %ymm3, %ymm2, %ymm1

    # Advance pointers
    addq    %r10, %rax               # ptr_A += stride_A
    addq    %r11, %rcx               # ptr_B += stride_B
    jmp     loop_k

end_k:
    # Scale by alpha
    vmulpd  %ymm0, %ymm1, %ymm1
    # Store result to B[i][j:j+4]
    vmovupd %ymm1, (%r14,%r9,8)

    # Next j block
    addq    $4, %r9
    jmp     loop_j_vec

# Scalar tail for remaining columns (1-3)
loop_j_scalar:
    cmpq    %rsi, %r9                # if j >= n, done with this row
    jge     end_j

    # Load B[i][j] into xmm1
    movsd   (%r14,%r9,8), %xmm1

    # Initialize inner loop pointers
    movq    %r12, %rax               # ptr_A = ptr_A_start
    leaq    (%r14,%r11), %rcx        # ptr_B = base_B_row_i + stride_B
    leaq    (%rcx,%r9,8), %rcx       # ptr_B += j*8

loop_k_scalar:
    cmpq    %r13, %rax               # while ptr_A < end_A
    jge     end_k_scalar

    movsd   (%rax), %xmm2            # A[k][i]
    movsd   (%rcx), %xmm3            # B[k][j]
    mulsd   %xmm3, %xmm2             # xmm2 = A * B
    addsd   %xmm2, %xmm1             # accumulate

    addq    %r10, %rax               # ptr_A += stride_A
    addq    %r11, %rcx               # ptr_B += stride_B
    jmp     loop_k_scalar

end_k_scalar:
    mulsd   %xmm0, %xmm1             # scale by alpha
    movsd   %xmm1, (%r14,%r9,8)      # store result

    incq    %r9
    jmp     loop_j_scalar

end_j:
    # Update running pointers for next i (i -> i+1)
    # ptr_A_start += 8 + stride_A
    addq    $8, %r12
    addq    %r10, %r12
    # end_A += 8
    addq    $8, %r13
    # base_B_row_i += stride_B
    addq    %r11, %r14

    incq    %r8
    jmp     loop_i

end_i:
    # Clean up AVX state
    vzeroupper

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.size trmm, .-trmm
