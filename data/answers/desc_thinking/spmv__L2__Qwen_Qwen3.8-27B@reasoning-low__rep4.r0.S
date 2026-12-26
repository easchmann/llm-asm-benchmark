    .globl spmv
    .type spmv, @function
    .text

spmv:
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x
    # [rsp+8] = y
    push   r12
    mov    r12, [rsp+16]          # r12 = y

    test   rdi, rdi
    jle    .Ldone

.Lrow_loop:
    mov    r10, [rdx]             # r10 = rowptr[i]   (start index)
    mov    r11, [rdx+8]           # r11 = rowptr[i+1] (end index)
    vxorpd ymm0, ymm0, ymm0      # accumulator = 0

    # --- 4-wide inner loop using AVX2 gather ---
.Linner_4:
    lea    r13, [r10+4]
    cmp    r13, r11
    jge    .Linner_rem
    vmovupd  ymm1, [rcx+r10*8]    # 4 column indices
    vgatherqpd ymm2, [r9], ymm1   # x[col[i..i+3]]
    vmovupd  ymm3, [r8+r10*8]     # val[i..i+3]
    vfmadd231pd ymm0, ymm3, ymm2  # acc += val * x[col]
    add    r10, 4
    jmp    .Linner_4

    # --- scalar remainder (0–3 elements) ---
.Linner_rem:
.Linner_1:
    cmp    r10, r11
    jge    .Linner_done
    mov    r14, [rcx+r10*8]        # r14 = col[r10]
    vmovsd ymm2, [r9+r14*8]        # ymm2[0] = x[col[r10]]
    vmovsd ymm3, [r8+r10*8]        # ymm3[0] = val[r10]
    vfmadd231sd ymm0, ymm3, ymm2   # acc[0] += val * x[col]
    inc    r10
    jmp    .Linner_1

.Linner_done:
    vmovsd ymm0, [r12]             # y[i] = acc
    add    rdx, 8                  # rowptr++
    add    r12, 8                  # y++
    dec    rdi
    jnz    .Lrow_loop

.Ldone:
    pop    r12
    vzeroupper
    ret

    .size spmv, .-spmv
