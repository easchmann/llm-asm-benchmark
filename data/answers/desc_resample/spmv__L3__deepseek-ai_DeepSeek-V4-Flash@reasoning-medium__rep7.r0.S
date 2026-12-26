# spmv - sparse matrix-vector multiplication (CSR format)
.text
.globl spmv
.type spmv, @function

spmv:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp            # Align stack to 16 bytes

    # Load y (7th argument) from stack.
    # At entry, stack: [return address][y]
    # After 6 pushes: y is at offset 56 from current rsp,
    # after subq $8, offset becomes 64.
    movq 64(%rsp), %r10      # r10 = y

    # Set up pointers and loop counter
    movq %rdi, %r12          # r12 = i = 0 (also used as loop index)
    movq %rdx, %r13          # r13 = rowptr
    movq %rcx, %r14          # r14 = col
    movq %r8, %r15           # r15 = val
    movq %r9, %rbx           # rbx = x

.L_row_loop:
    cmpq %rdi, %r12          # if i >= nrows, done
    jge .L_done

    # start = rowptr[i]
    movq (%r13,%r12,8), %rax
    # end = rowptr[i+1]
    movq 8(%r13,%r12,8), %rcx

    cmpq %rax, %rcx          # if empty row
    je .L_store_zero

    # sum = 0.0
    xorpd %xmm0, %xmm0
    movq %rax, %r8           # j = start

.L_col_loop:
    movq (%r14,%r8,8), %rdx        # col[j]
    movsd (%r15,%r8,8), %xmm1      # val[j]
    mulsd (%rbx,%rdx,8), %xmm1     # val[j] * x[col[j]]
    addsd %xmm1, %xmm0             # sum += ...

    incq %r8
    cmpq %rcx, %r8
    jne .L_col_loop

    movsd %xmm0, (%r10,%r12,8)     # y[i] = sum
    jmp .L_next_row

.L_store_zero:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r10,%r12,8)     # y[i] = 0.0

.L_next_row:
    incq %r12
    jmp .L_row_loop

.L_done:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size spmv, .-spmv
