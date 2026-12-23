.section .text
.globl spmv
.type spmv, @function
spmv:
    # Load y pointer (7th argument on stack)
    mov 8(%rsp), %r10

    # Save callee-saved registers we will use
    push %r12
    push %r13
    push %r14
    push %r15

    # Outer loop over rows (i from 0 to nrows-1)
    xor %r11, %r11            # i = 0
.Louter_loop:
    cmp %rdi, %r11            # compare i with nrows
    jge .Ldone

    # Load rowptr[i] and rowptr[i+1]
    mov (%rdx, %r11, 8), %r12     # row_start = rowptr[i]
    mov 8(%rdx, %r11, 8), %r13    # row_end   = rowptr[i+1]

    # Initialize sum to zero
    xorpd %xmm0, %xmm0

    # Check for empty row
    cmp %r12, %r13
    je .Lstore_zero

    # Inner loop over nonzeros in row
    mov %r12, %r14            # j = row_start
.Linner_loop:
    cmp %r13, %r14
    jge .Linner_done

    # Load column index and value
    mov (%rcx, %r14, 8), %r15     # col_idx = col[j]
    movsd (%r8, %r14, 8), %xmm1   # val = val[j]
    movsd (%r9, %r15, 8), %xmm2   # x_val = x[col_idx]

    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    inc %r14
    jmp .Linner_loop

.Linner_done:
    # Store sum to y[i]
    movsd %xmm0, (%r10, %r11, 8)
    jmp .Lnext_row

.Lstore_zero:
    # Store zero for empty row
    movsd %xmm0, (%r10, %r11, 8)

.Lnext_row:
    inc %r11
    jmp .Louter_loop

.Ldone:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
