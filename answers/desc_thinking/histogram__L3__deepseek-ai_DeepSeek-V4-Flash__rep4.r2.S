    .text
    .globl histogram
histogram:
    # Save callee-saved registers we'll use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers
    movq %rdi, %r12          # n
    movq %rsi, %r13          # data
    movq %rdx, %r14          # nbins
    movq %rcx, %r15          # hist

    # Zero out hist array
    xorl %eax, %eax          # i = 0
.Lzero_loop:
    cmpq %r14, %rax          # if i >= nbins, done
    jge .Lzero_done
    movq $0, (%r15, %rax, 8)
    incq %rax
    jmp .Lzero_loop
.Lzero_done:

    # Count elements
    xorl %eax, %eax          # i = 0
.Lcount_loop:
    cmpq %r12, %rax          # if i >= n, done
    jge .Ldone
    movq (%r13, %rax, 8), %rbx   # val = data[i]
    incq (%r15, %rbx, 8)         # hist[val]++
    incq %rax
    jmp .Lcount_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
