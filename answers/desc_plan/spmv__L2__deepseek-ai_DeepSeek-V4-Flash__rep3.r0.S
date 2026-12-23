.globl spmv

.text

spmv:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load y pointer from stack (original first stack argument after return address)
    movq 8(%rsp), %r11

    # Copy base pointers to callee-saved registers
    movq %rdx, %r12          # rowptr
    movq %r9,  %r10          # x

    # Set up row loop counter
    xorl %ebx, %ebx          # i = 0

.Lrow_loop:
    cmpq %rdi, %rbx
    jae  .Ldone

    # Load start = rowptr[i] and end = rowptr[i+1]
    movq (%r12,%rbx,8), %r15   # start index
    movq %rbx, %rax
    incq %rax
    movq (%r12,%rax,8), %rbp   # end index

    # Check if row is empty
    cmpq %rbp, %r15
    je   .Lempty_row

    # Initialize accumulator to 0.0
    vxorpd %xmm0, %xmm0, %xmm0

    # Set up pointers to col and val for this row
    leaq (%rcx,%r15,8), %r13   # col_ptr = col + 8*start
    leaq (%r8, %r15,8), %r14   # val_ptr = val + 8*start

    # Loop counter k = start
    movq %r15, %rax            # k (index)

.Linner_loop:
    cmpq %rbp, %rax
    jge  .Linner_done

    # Load col[k] and val[k]
    movq (%r13), %rdx          # column index
    vmovsd (%r14), %xmm1       # val[k]

    # Load x[col]
    vmovsd (%r10,%rdx,8), %xmm2

    # FMA: acc += val[k] * x[col]
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # Advance pointers
    addq $8, %r13
    addq $8, %r14
    incq %rax
    jmp  .Linner_loop

.Linner_done:
    # Store accumulator to y[i]
    vmovsd %xmm0, (%r11,%rbx,8)
    jmp  .Lnext_row

.Lempty_row:
    # Store 0.0 to y[i]
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r11,%rbx,8)

.Lnext_row:
    incq %rbx
    jmp  .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
