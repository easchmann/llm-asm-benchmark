.text
.globl histogram
histogram:
    # Arguments:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r13        # r13 = n
    movq %rsi, %r14        # r14 = data
    movq %rdx, %r15        # r15 = nbins
    movq %rcx, %r12        # r12 = hist

    # Zero out hist array - fix indexing
    xorl %eax, %eax
    movq %r15, %rcx
.Lzero_hist:
    testq %rcx, %rcx
    jz .Lzero_done
    movq %rax, -8(%r12,%rcx,8)   # write at [rcx-1]
    decq %rcx
    jmp .Lzero_hist
.Lzero_done:

    # Main counting loop
    xorl %eax, %eax              # clear eax
    movq %r13, %rcx              # rcx = n (remaining elements)
    movq %r14, %rsi              # rsi = current data pointer

.Lcount_loop:
    testq %rcx, %rcx
    jz .Ldone
    movq (%rsi), %r8
    incl (%r12,%r8,8)            # increment hist[data[i]]
    addq $8, %rsi                # move to next element
    decq %rcx
    jmp .Lcount_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
