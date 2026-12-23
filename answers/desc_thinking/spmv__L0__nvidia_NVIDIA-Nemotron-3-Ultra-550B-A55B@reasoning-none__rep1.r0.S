.text
.globl spmv
.type spmv, @function
spmv:
    # Prologue
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Argument registers (System V AMD64 ABI):
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col
    # r8 = val, r9 = x
    # [rsp+48] = y (6th arg on stack, 5 pushes * 8 = 40, return addr 8 -> 48)
    
    movq %rdi, %r12          # r12 = nrows
    movq %rdx, %r13          # r13 = rowptr
    movq %rcx, %r14          # r14 = col
    movq %r8, %r15           # r15 = val
    movq 48(%rsp), %r11      # r11 = y
    movq %r9, %r10           # r10 = x

    testq %r12, %r12
    jle .L_done

    xorq %rbp, %rbp          # rbp = i (row index)

.L_outer_loop:
    # Load rowptr[i] and rowptr[i+1]
    movq (%r13,%rbp,8), %rax     # rax = rowptr[i]
    movq 8(%r13,%rbp,8), %rdx    # rdx = rowptr[i+1]
    
    cmpq %rax, %rdx
    je .L_empty_row             # If start == end, row is empty

    xorpd %xmm0, %xmm0          # xmm0 = sum (scalar double)
    movq %rax, %rbx             # rbx = k (iterator)

.L_inner_loop:
    # Load col[k] and val[k]
    movq (%r14,%rbx,8), %rax     # rax = col[k]
    movsd (%r15,%rbx,8), %xmm1   # xmm1 = val[k]
    
    # Load x[col[k]]
    mulsd (%r10,%rax,8), %xmm1   # xmm1 = val[k] * x[col[k]]
    
    addsd %xmm1, %xmm0           # sum += val[k] * x[col[k]]
    
    incq %rbx                    # k++
    cmpq %rdx, %rbx
    jne .L_inner_loop

.L_store_result:
    movsd %xmm0, (%r11,%rbp,8)   # y[i] = sum

.L_empty_row:
    incq %rbp                    # i++
    cmpq %r12, %rbp
    jne .L_outer_loop

.L_done:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size spmv, .-spmv
