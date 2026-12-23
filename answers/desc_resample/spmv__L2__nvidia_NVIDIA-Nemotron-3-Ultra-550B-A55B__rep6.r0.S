.section .text
.global spmv
.type spmv, @function
spmv:
    # Prologue: save callee-saved register r12
    pushq %r12
    .cfi_def_cfa_offset 16
    .cfi_offset %r12, -16

    # Load 7th argument (y) from stack (after push, it's at 16(%rsp))
    movq 16(%rsp), %r10          # r10 = y

    # Move nrows to rsi for loop bound, use rdi as row index i
    movq %rdi, %rsi              # rsi = nrows
    xorq %rdi, %rdi              # rdi = i = 0

.loop_rows:
    cmpq %rsi, %rdi
    jge .done                    # if i >= nrows, exit

    # Load rowptr[i] and rowptr[i+1]
    movq (%rdx, %rdi, 8), %rax   # rax = start = rowptr[i]
    movq 8(%rdx, %rdi, 8), %r11  # r11 = end = rowptr[i+1]

    # Initialize sum = 0.0
    vxorpd %xmm0, %xmm0, %xmm0   # xmm0 = 0.0

    # Check for empty row
    cmpq %rax, %r11
    je .store_result

.inner_loop:
    # Load column index and value
    movq (%rcx, %rax, 8), %r12   # r12 = col[j]
    vmovsd (%r8, %rax, 8), %xmm1 # xmm1 = val[j]

    # Load x[col[j]]
    vmovsd (%r9, %r12, 8), %xmm2 # xmm2 = x[col[j]]

    # Multiply and accumulate: sum += val * x
    vmulsd %xmm2, %xmm1, %xmm1   # xmm1 = val * x
    vaddsd %xmm1, %xmm0, %xmm0   # xmm0 += xmm1

    incq %rax                    # j++
    cmpq %r11, %rax
    jne .inner_loop

.store_result:
    # Store result to y[i]
    vmovsd %xmm0, (%r10, %rdi, 8)

    incq %rdi                    # i++
    jmp .loop_rows

.done:
    # Epilogue: restore r12 and return
    popq %r12
    .cfi_def_cfa_offset 8
    ret

.size spmv, .-spmv
