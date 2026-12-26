    .text
.globl spmv
spmv:
    # Prologue: save callee-saved registers and set up frame pointer
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # y is at 16(%rbp) (pushed rbp, return address, then original y)
    movq 16(%rbp), %r15          # r15 = y

    # Save CSR base pointers in callee-saved registers
    movq %rdx, %rbx              # rbx = rowptr
    movq %rcx, %r12              # r12 = col
    movq %r8, %r13               # r13 = val
    movq %r9, %r14               # r14 = x

    # r11 = nrows, then use rdi as row index i
    movq %rdi, %r11
    xorl %edi, %edi              # i = 0

.Lrow_loop:
    cmpq %r11, %rdi              # if i >= nrows, done
    jge .Ldone

    # Load start and end indices for this row
    movq (%rbx,%rdi,8), %rax     # start = rowptr[i]
    movq 8(%rbx,%rdi,8), %rdx    # end   = rowptr[i+1]

    # Compute pointers to this row's nonzero elements
    leaq (%r13,%rax,8), %r8      # val_ptr = val + start
    leaq (%r12,%rax,8), %r9      # col_ptr = col + start
    leaq (%r13,%rdx,8), %r10     # val_end = val + end

    # Initialize sum = 0
    xorpd %xmm0, %xmm0

.Lcol_loop:
    cmpq %r10, %r8               # while val_ptr < val_end
    jae .Lrow_done

    # Load col index and val
    movq (%r9), %rax             # col_idx = *col_ptr
    movsd (%r8), %xmm1           # val      = *val_ptr

    # Load x[col_idx]
    movsd (%r14,%rax,8), %xmm2   # x_val = x[col_idx]

    # sum += val * x_val
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    # Advance pointers
    addq $8, %r8
    addq $8, %r9
    jmp .Lcol_loop

.Lrow_done:
    # Store result
    movsd %xmm0, (%r15,%rdi,8)   # y[i] = sum

    incq %rdi
    jmp .Lrow_loop

.Ldone:
    # Epilogue: restore registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
