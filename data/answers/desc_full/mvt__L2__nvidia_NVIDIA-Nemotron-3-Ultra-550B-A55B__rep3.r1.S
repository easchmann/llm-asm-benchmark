.text
.globl mvt
.type mvt, @function
mvt:
.cfi_startproc
    push %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    push %r12
    .cfi_def_cfa_offset 24
    .cfi_offset %r12, -24
    push %r13
    .cfi_def_cfa_offset 32
    .cfi_offset %r13, -32

    mov %rdi, %rbx                # rbx = n
    mov %rbx, %r12
    and $-4, %r12                 # r12 = vector_limit = n & -4
    lea (,%rbx,8), %r11           # r11 = n * 8 (row stride in bytes)

    # x1 += A * y_1
    mov %r9, %r10                 # r10 = current row of A
    xor %rdi, %rdi                # i = 0
.L_x1_outer:
    cmp %rbx, %rdi
    jge .L_x1_done

    vxorpd %ymm0, %ymm0, %ymm0    # accumulator = 0
    xor %r13, %r13                # j = 0
.L_x1_inner_vec:
    cmp %r12, %r13
    jge .L_x1_inner_scalar
    vmovupd (%rcx,%r13,8), %ymm1          # load y_1[j:j+4]
    vmovupd (%r10,%r13,8), %ymm2          # load A[i][j:j+4]
    vmulpd %ymm2, %ymm1, %ymm1            # ymm1 = y_1 * A_row
    vaddpd %ymm1, %ymm0, %ymm0            # accumulate
    add $4, %r13
    jmp .L_x1_inner_vec

.L_x1_inner_scalar:
    # horizontal sum of the vector accumulator
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0           # xmm0[0] holds sum of 4 elements

.L_x1_scalar_loop:
    cmp %rbx, %r13
    jge .L_x1_scalar_done
    vmovsd (%rcx,%r13,8), %xmm1           # load y_1[j]
    vmovsd (%r10,%r13,8), %xmm2           # load A[i][j]
    vmulsd %xmm2, %xmm1, %xmm1            # multiply
    vaddsd %xmm1, %xmm0, %xmm0            # accumulate
    inc %r13
    jmp .L_x1_scalar_loop

.L_x1_scalar_done:
    vmovsd (%rsi,%rdi,8), %xmm1           # load x1[i]
    vaddsd %xmm1, %xmm0, %xmm0            # add accumulated sum
    vmovsd %xmm0, (%rsi,%rdi,8)           # store x1[i]

    inc %rdi
    add %r11, %r10                        # advance to next row of A
    jmp .L_x1_outer

.L_x1_done:
    # x2 += A^T * y_2
    mov %r9, %r10                 # r10 = current row of A (for A^T, rows of A are columns of A^T)
    xor %rdi, %rdi                # j = 0
.L_x2_outer:
    cmp %rbx, %rdi
    jge .L_x2_done

    vmovsd (%r8,%rdi,8), %xmm0            # load y_2[j]
    vbroadcastsd %xmm0, %ymm0             # broadcast to 4 doubles
    xor %r13, %r13                # i = 0
.L_x2_inner_vec:
    cmp %r12, %r13
    jge .L_x2_inner_scalar
    vmovupd (%rdx,%r13,8), %ymm1          # load x2[i:i+4]
    vmovupd (%r10,%r13,8), %ymm2          # load A[j][i:i+4]
    vmulpd %ymm0, %ymm2, %ymm2            # ymm2 = A_row * y_2[j]
    vaddpd %ymm2, %ymm1, %ymm1            # accumulate into x2
    vmovupd %ymm1, (%rdx,%r13,8)          # store x2[i:i+4]
    add $4, %r13
    jmp .L_x2_inner_vec

.L_x2_inner_scalar:
.L_x2_scalar_loop:
    cmp %rbx, %r13
    jge .L_x2_scalar_done
    vmovsd (%rdx,%r13,8), %xmm1           # load x2[i]
    vmovsd (%r10,%r13,8), %xmm2           # load A[j][i]
    vmulsd %xmm0, %xmm2, %xmm2            # multiply by y_2[j]
    vaddsd %xmm2, %xmm1, %xmm1            # accumulate
    vmovsd %xmm1, (%rdx,%r13,8)           # store x2[i]
    inc %r13
    jmp .L_x2_scalar_loop

.L_x2_scalar_done:
    inc %rdi
    add %r11, %r10                        # advance to next row of A
    jmp .L_x2_outer

.L_x2_done:
    pop %r13
    .cfi_def_cfa_offset 24
    pop %r12
    .cfi_def_cfa_offset 16
    pop %rbx
    .cfi_def_cfa_offset 8
    ret
.cfi_endproc
.size mvt, .-mvt
