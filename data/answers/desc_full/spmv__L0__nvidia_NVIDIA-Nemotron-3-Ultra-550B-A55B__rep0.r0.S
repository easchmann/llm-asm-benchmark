.section .text
.globl spmv
.type spmv, @function
spmv:
    pushq %r12                    # Save callee-saved register
    movq 16(%rsp), %r10           # Load y (7th argument) from stack
    movq %rdi, %r11               # nrows -> r11
    xorq %rdi, %rdi               # i = 0

.row_loop:
    cmpq %r11, %rdi               # Compare i with nrows
    jge .done                     # Exit if i >= nrows

    # Load rowptr[i] and rowptr[i+1]
    movq %rdi, %rax
    shlq $3, %rax                 # rax = i * 8
    movq (%rdx, %rax), %rsi       # rsi = rowptr[i] (start index k)
    movq 8(%rdx, %rax), %r12      # r12 = rowptr[i+1] (end index)
    cmpq %r12, %rsi
    jge .empty_row                # Skip if row is empty

    xorpd %xmm0, %xmm0            # s = 0.0

.inner_loop:
    movq (%rcx, %rsi, 8), %rax    # rax = col[k]
    movsd (%r8, %rsi, 8), %xmm1   # xmm1 = val[k]
    movsd (%r9, %rax, 8), %xmm2   # xmm2 = x[col[k]]
    mulsd %xmm2, %xmm1            # xmm1 = val[k] * x[col[k]]
    addsd %xmm1, %xmm0            # s += ...
    incq %rsi                     # k++
    cmpq %r12, %rsi
    jl .inner_loop                # Loop while k < rowptr[i+1]

    movsd %xmm0, (%r10, %rdi, 8)  # y[i] = s
    jmp .next_row

.empty_row:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r10, %rdi, 8)  # y[i] = 0.0

.next_row:
    incq %rdi                     # i++
    jmp .row_loop

.done:
    popq %r12                     # Restore callee-saved register
    ret
.size spmv, .-spmv
