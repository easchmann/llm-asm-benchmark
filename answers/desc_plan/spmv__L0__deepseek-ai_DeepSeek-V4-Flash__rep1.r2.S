    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Now stack layout: 8(%rsp)=y, 16(%rsp)=return address, 24(%rsp)... saved regs
    
    # Move val (%r8) to %r15 first (it's a pointer, not floating point)
    movq    %r8, %r15           # val
    
    # Load y from stack
    movq    8(%rsp), %r8        # y
    
    # Move rowptr, col to callee-saved registers
    movq    %rdx, %r13          # rowptr
    movq    %rcx, %r14          # col
    
    # Keep nrows in %rsi, x in %r9, y now in %r8, val in %r15

    # Initialize row counter
    xorl    %r12d, %r12d        # i = 0

.Louter_loop:
    # Check if i < nrows
    cmpq    %rsi, %r12
    jge     .Ldone

    # Load rowptr[i] and rowptr[i+1]
    movq    (%r13,%r12,8), %rbx     # start = rowptr[i]
    movq    %r12, %rax
    incq    %rax
    movq    (%r13,%rax,8), %r11     # end = rowptr[i+1]

    # Check for empty row
    cmpq    %r11, %rbx
    jae     .Lempty_row

    # Initialize scalar accumulator (xmm0 = 0)
    vxorpd  %xmm0, %xmm0, %xmm0

    # Process elements one by one (scalar loop for simplicity and correctness)
    movq    %rbx, %rax          # k = start
.Lscalar_iter:
    cmpq    %r11, %rax
    jge     .Lstore_result

    movq    (%r14,%rax,8), %rcx     # col[k]
    movsd   (%r9,%rcx,8), %xmm1     # x[col[k]]
    mulsd   (%r15,%rax,8), %xmm1    # val[k] * x[col[k]]
    addsd   %xmm1, %xmm0            # s +=
    incq    %rax
    jmp     .Lscalar_iter

.Lstore_result:
    # Store result to y[i]
    movsd   %xmm0, (%r8,%r12,8)
    jmp     .Lnext_row

.Lempty_row:
    # Store 0.0 to y[i]
    vxorpd  %xmm0, %xmm0, %xmm0
    movsd   %xmm0, (%r8,%r12,8)

.Lnext_row:
    incq    %r12
    jmp     .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size spmv, .-spmv
