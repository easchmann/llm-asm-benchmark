.section .text
.globl mvt
.type mvt, @function
mvt:
    # Prologue: save callee-saved registers and set up stack frame
    subq    $32, %rsp
    movq    %rbx, (%rsp)
    movq    %r12, 8(%rsp)
    movq    %r13, 16(%rsp)

    # Copy arguments to working registers
    movq    %rdi, %r12                # n
    leaq    (,%r12,8), %r13           # n8 = n * 8 (row stride in bytes)

    # ------------------------------------------------------------------
    # Pass 1: x1 += A * y_1
    # ------------------------------------------------------------------
    movq    %r9, %r11                 # row_ptr = A
    # x1 pointer in %rsi, y_1 base in %rcx
    xorq    %rbx, %rbx                # i = 0

.Lpass1_outer:
    cmpq    %r12, %rbx
    jge     .Lpass1_done

    # Load current x1[i] into xmm4 (low 64 bits)
    vmovsd  (%rsi), %xmm4

    # Clear vector accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # Inner vector loop (j = 0 .. n-1 step 4)
    xorq    %r10, %r10                # j = 0

.Lpass1_inner_vec:
    # Check if we have at least 4 elements remaining
    leaq    4(%r10), %rax
    cmpq    %r12, %rax
    jg      .Lpass1_inner_scalar

    # Load 4 doubles from y_1 and current row of A
    vmovupd (%rcx,%r10,8), %ymm1      # y_1[j:j+4]
    vmovupd (%r11,%r10,8), %ymm2      # A[i*n + j : i*n + j+4]

    # Multiply and accumulate
    vmulpd  %ymm1, %ymm2, %ymm3       # ymm3 = ymm1 * ymm2
    vaddpd  %ymm3, %ymm0, %ymm0       # ymm0 += ymm3

    addq    $4, %r10
    jmp     .Lpass1_inner_vec

.Lpass1_inner_scalar:
    # Horizontal sum of ymm0 -> xmm0 (low 64 bits)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0       # sum in low 64 bits of xmm0

    # Add accumulated dot product to x1[i]
    vaddsd  %xmm0, %xmm4, %xmm4

    # Scalar cleanup for remaining elements (j from r10 to n-1)
.Lpass1_scalar_loop:
    cmpq    %r12, %r10
    jge     .Lpass1_scalar_done

    vmovsd  (%rcx,%r10,8), %xmm5      # y_1[j]
    vmulsd  (%r11,%r10,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    incq    %r10
    jmp     .Lpass1_scalar_loop

.Lpass1_scalar_done:
    # Store result back to x1[i]
    vmovsd  %xmm4, (%rsi)

    # Advance to next row
    addq    $8, %rsi                  # x1_ptr += 8
    addq    %r13, %r11                # row_ptr += n8
    incq    %rbx
    jmp     .Lpass1_outer

.Lpass1_done:
    # ------------------------------------------------------------------
    # Pass 2: x2 += A^T * y_2
    # ------------------------------------------------------------------
    movq    %r9, %r11                 # row_ptr = A (reset to first row)
    # y_2 pointer in %r8, x2 base in %rdx
    xorq    %rbx, %rbx                # j = 0

.Lpass2_outer:
    cmpq    %r12, %rbx
    jge     .Lpass2_done

    # Broadcast y_2[j] to all lanes of ymm0
    vbroadcastsd (%r8), %ymm0

    # Inner vector loop (i = 0 .. n-1 step 4)
    xorq    %r10, %r10                # i = 0

.Lpass2_inner_vec:
    leaq    4(%r10), %rax
    cmpq    %r12, %rax
    jg      .Lpass2_inner_scalar

    # Load 4 doubles from x2 and current row of A
    vmovupd (%rdx,%r10,8), %ymm1      # x2[i:i+4]
    vmovupd (%r11,%r10,8), %ymm2      # A[j*n + i : j*n + i+4]

    # Multiply by broadcast y_2[j] and add to x2 segment
    vmulpd  %ymm0, %ymm2, %ymm3       # ymm3 = y_2[j] * A_row[i:i+4]
    vaddpd  %ymm3, %ymm1, %ymm1       # ymm1 += ymm3
    vmovupd %ymm1, (%rdx,%r10,8)      # store back to x2

    addq    $4, %r10
    jmp     .Lpass2_inner_vec

.Lpass2_inner_scalar:
    # Scalar cleanup for remaining elements (i from r10 to n-1)
.Lpass2_scalar_loop:
    cmpq    %r12, %r10
    jge     .Lpass2_scalar_done

    vmovsd  (%rdx,%r10,8), %xmm1      # x2[i]
    vmulsd  (%r11,%r10,8), %xmm0, %xmm2  # A[j*n+i] * y_2[j] (xmm0 = low lane of ymm0)
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%r10,8)
    incq    %r10
    jmp     .Lpass2_scalar_loop

.Lpass2_scalar_done:
    # Advance to next row / next y_2 element
    addq    $8, %r8                   # y2_ptr += 8
    addq    %r13, %r11                # row_ptr += n8
    incq    %rbx
    jmp     .Lpass2_outer

.Lpass2_done:
    # Epilogue: restore callee-saved registers and return
    movq    (%rsp), %rbx
    movq    8(%rsp), %r12
    movq    16(%rsp), %r13
    addq    $32, %rsp
    ret

.size mvt, .-mvt
