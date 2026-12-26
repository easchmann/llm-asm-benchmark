.text
.globl spmv
.type spmv, @function
spmv:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers
    movq %rdi, %r12          # nrows
    movq %rdx, %r13          # rowptr
    movq %rcx, %r14          # col
    movq %r8,  %r15          # val
    movq %r9,  %rbx          # x
    # y is the 7th argument, located at 8(%rsp) at entry.
    # After 6 pushes (48 bytes), it is at 56(%rsp).
    movq 56(%rsp), %rbp      # y

    # Initialize row index
    xorq %rax, %rax          # i = 0

.Louter:
    cmpq %r12, %rax
    jge .Ldone               # if i >= nrows, exit

    # Zero accumulator for this row
    xorpd %xmm0, %xmm0

    # Load rowptr[i] and rowptr[i+1]
    movq (%r13,%rax,8), %rdx     # start = rowptr[i]
    movq 8(%r13,%rax,8), %rsi    # end   = rowptr[i+1]

    cmpq %rsi, %rdx
    je .Lstore                 # empty row -> store 0

    # Set up pointers for inner loop
    leaq (%r15,%rdx,8), %rdi   # val_ptr  = val + start*8
    leaq (%r14,%rdx,8), %rcx   # col_ptr  = col + start*8
    leaq (%r14,%rsi,8), %rsi   # col_end  = col + end*8

.Linner:
    cmpq %rsi, %rcx
    jge .Lstore                # reached end of row

    movq (%rcx), %r8           # column index
    movsd (%rdi), %xmm1        # matrix value
    movsd (%rbx,%r8,8), %xmm2  # x[column]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    addq $8, %rdi
    addq $8, %rcx
    jmp .Linner

.Lstore:
    movsd %xmm0, (%rbp,%rax,8) # y[i] = sum

    incq %rax
    jmp .Louter

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
