    .globl atax
    .text

atax:
    # Save callee-saved registers (not needed here, but for clarity)
    # m in rdi, n in rsi, A in rdx, x in rcx, y in r8, tmp in r9

    # Clear y vector part
    xor r10, r10
    mov rsi, r11
    and r11, -4               # r11 = n & ~3 (vector count)
    test r11, r11
    jz .clear_y_scalar
.clear_y_vector:
    vxorpd ymm0, ymm0, ymm0
    vmovupd [r8 + 8*r10], ymm0
    add r10, 4
    cmp r10, r11
    jl .clear_y_vector

.clear_y_scalar:
    cmp r10, rsi
    jge .clear_y_done
.clear_y_scalar_loop:
    vxorpd xmm0, xmm0, xmm0
    vmovsd [r8 + 8*r10], xmm0
    inc r10
    cmp r10, rsi
    jl .clear_y_scalar_loop
.clear_y_done:

    # Outer row loop: for i = 0 to m-1
    xor r9, r9               # tmp index (also used as row counter)
    mov rax, rdi             # save m
    xor rdi, rdi             # row counter i = 0

.row_loop:
    cmp rdi, rax
    jge .row_loop_end

    # Compute dot product s = sum_j A[i][j] * x[j]
    vxorpd ymm0, ymm0, ymm0   # accumulate partial sums

    xor r10, r10
    test r11, r11
    jz .dot_scalar

.dot_vector:
    vmovupd ymm1, [rdx + 8*r10]      # A[i][j..j+3]
    vmovupd ymm2, [rcx + 8*r10]      # x[j..j+3]
    vmulpd ymm1, ymm1, ymm2
    vaddpd ymm0, ymm0, ymm1
    add r10, 4
    cmp r10, r11
    jl .dot_vector

    # Reduce ymm0 to scalar s
    vextractf128 xmm1, ymm0, 1
    vaddpd xmm0, xmm0, xmm1
    vhaddpd xmm0, xmm0, xmm0
    vmovsd xmm3, xmm0, xmm0   # xmm3 = s (lower 64 bits)

.dot_scalar:
    cmp r10, rsi
    jge .store_tmp
.dot_scalar_loop:
    vmovsd xmm1, [rdx + 8*r10]
    vmovsd xmm2, [rcx + 8*r10]
    vmulsd xmm1, xmm1, xmm2
    vaddsd xmm3, xmm3, xmm1
    inc r10
    cmp r10, rsi
    jl .dot_scalar_loop

.store_tmp:
    vmovsd [r9], xmm3        # tmp[i] = s

    # Update y[j] += A[i][j] * s for all j
    # Broadcast s
    vbroadcastsd ymm4, [r9]

    xor r10, r10
    test r11, r11
    jz .update_scalar

.update_vector:
    vmovupd ymm1, [rdx + 8*r10]      # A[i][j..j+3]
    vmulpd ymm1, ymm1, ymm4          # A[i][j..j+3] * s
    vmovupd ymm2, [r8 + 8*r10]       # y[j..j+3]
    vaddpd ymm1, ymm2, ymm1
    vmovupd [r8 + 8*r10], ymm1
    add r10, 4
    cmp r10, r11
    jl .update_vector

.update_scalar:
    cmp r10, rsi
    jge .next_row
.update_scalar_loop:
    vmovsd xmm1, [rdx + 8*r10]
    vmulsd xmm1, xmm1, xmm3
    vmovsd xmm2, [r8 + 8*r10]
    vaddsd xmm1, xmm2, xmm1
    vmovsd [r8 + 8*r10], xmm1
    inc r10
    cmp r10, rsi
    jl .update_scalar_loop

.next_row:
    add rdx, rsi, 3          # advance A row pointer: 8 * n
    shl rdx, 3
    add r9, 8                # tmp pointer
    inc rdi                  # row counter
    jmp .row_loop

.row_loop_end:
    vzeroupper
    ret
