.section .text
.globl spmv
.type spmv, @function
spmv:
    .cfi_startproc
    /* Load 7th argument (y) from stack */
    mov 8(%rsp), %r10          # y = stack[1]
    /* Save callee-saved register %r12 */
    push %r12
    .cfi_def_cfa_offset 16
    .cfi_offset %r12, -16

    /* Outer loop over rows: i from 0 to nrows-1 */
    xor %r11, %r11             # i = 0
.Louter:
    cmp %rdi, %r11             # compare i with nrows
    jge .Louter_end            # if i >= nrows, exit

    /* Load rowptr[i] and rowptr[i+1] */
    mov (%rdx, %r11, 8), %rax  # start = rowptr[i]
    mov 8(%rdx, %r11, 8), %rsi # end   = rowptr[i+1]

    /* Initialize accumulator to 0.0 */
    xorpd %xmm0, %xmm0

    /* Check for empty row */
    cmp %rax, %rsi
    jle .Linner_end            # if start >= end, skip inner loop

    /* Inner loop over non-zero elements of row i */
.Linner:
    mov (%rcx, %rax, 8), %r12  # col_idx = col[j]
    movsd (%r8, %rax, 8), %xmm1 # val_j = val[j]
    movsd (%r9, %r12, 8), %xmm2 # x_val = x[col_idx]
    mulsd %xmm1, %xmm2         # val_j * x_val
    addsd %xmm2, %xmm0         # accumulator += ...
    inc %rax                   # j++
    cmp %rax, %rsi
    jne .Linner                # loop until j == end

.Linner_end:
    /* Store result y[i] */
    movsd %xmm0, (%r10, %r11, 8)
    inc %r11                   # i++
    jmp .Louter

.Louter_end:
    /* Restore callee-saved register and return */
    pop %r12
    .cfi_def_cfa_offset 8
    ret
    .cfi_endproc
.size spmv, .-spmv
