.text
.globl spmv
spmv:
    # Arguments (System V AMD64 ABI):
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr (const long *)
    # %rcx = col (const long *)
    # %r8 = val (const double *)
    # %r9 = x (const double *)
    # 8(%rsp) = y (double *)
    
    # Save y pointer before modifying stack
    movq 8(%rsp), %r10
    
    # Set up stack frame and save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    
    # Initialize row counter
    xorq %r11, %r11
    
.row_loop:
    cmpq %rdi, %r11
    jge .done
    
    # Load rowptr[i] and rowptr[i+1]
    movq %r11, %rax
    shlq $3, %rax              # multiply by 8 (sizeof long)
    movq (%rdx, %rax), %r12    # rowptr[i]
    movq 8(%rdx, %rax), %r13   # rowptr[i+1]
    
    # Initialize accumulator sum = 0.0
    xorpd %xmm0, %xmm0
    
    # Initialize element counter j = rowptr[i]
    movq %r12, %rbx
    
.col_loop:
    cmpq %r13, %rbx
    jge .col_done
    
    # Load col[j]
    movq %rbx, %rax
    shlq $3, %rax              # multiply by 8
    movq (%rcx, %rax), %r14    # col[j] = column index
    
    # Load val[j]
    movsd (%r8, %rax), %xmm1
    
    # Load x[col[j]]
    movq %r14, %rax
    shlq $3, %rax              # multiply by 8
    movsd (%r9, %rax), %xmm2
    
    # Accumulate: sum += val[j] * x[col[j]]
    mulsd %xmm2, %xmm1         # xmm1 = val[j] * x[col[j]]
    addsd %xmm1, %xmm0         # xmm0 = xmm0 + xmm1
    
    # Next element
    incq %rbx
    jmp .col_loop
    
.col_done:
    # Store result y[i] = sum
    movq %r11, %rax
    shlq $3, %rax              # multiply by 8
    movsd %xmm0, (%r10, %rax)
    
    # Next row
    incq %r11
    jmp .row_loop
    
.done:
    # Restore callee-saved registers
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
