.text
.globl spmv
.type spmv, @function

spmv:
    pushq %rbx                    # Save callee-saved register
    movq %rdi, %rbx               # RBX = nrows
    movq 16(%rsp), %r10           # R10 = y (after push, y is at 16(%rsp))
    # RDX = rowptr, RCX = col, R8 = val, R9 = x (already in registers per System V ABI)
    xorq %r11, %r11               # R11 = i (row index) = 0

.outer_loop:
    cmpq %rbx, %r11               # Compare i with nrows
    jge .done                     # If i >= nrows, exit

    movq (%rdx), %rax             # RAX = rowptr[i] (start index)
    movq 8(%rdx), %rsi            # RSI = rowptr[i+1] (end index)
    addq $8, %rdx                 # Advance rowptr pointer for next row
    xorpd %xmm0, %xmm0            # XMM0 = sum = 0.0

    cmpq %rsi, %rax               # If start >= end, row is empty
    jge .inner_done

.inner_loop:
    movq (%rcx, %rax, 8), %rdi    # RDI = col[RAX] (column index)
    movsd (%r8, %rax, 8), %xmm1   # XMM1 = val[RAX]
    movsd (%r9, %rdi, 8), %xmm2   # XMM2 = x[col[RAX]]
    mulsd %xmm2, %xmm1            # XMM1 = val[RAX] * x[col[RAX]]
    addsd %xmm1, %xmm0            # sum += ...
    incq %rax                     # Next nonzero in row
    cmpq %rsi, %rax
    jl .inner_loop                # Loop while RAX < end

.inner_done:
    movsd %xmm0, (%r10, %r11, 8)  # y[i] = sum
    incq %r11                     # i++
    jmp .outer_loop

.done:
    popq %rbx                     # Restore RBX
    ret
