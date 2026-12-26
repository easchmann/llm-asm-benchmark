# histogram function
.section .text
.globl histogram
histogram:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers
    movq %rdi, %r12    # n
    movq %rsi, %r13    # data
    movq %rdx, %r14    # nbins
    movq %rcx, %r15    # hist

    # Zero out hist
    movq %r15, %rdi
    movq %r14, %rcx
    xorl %eax, %eax
    rep stosq

    # Main counting loop
    xorl %ebx, %ebx    # i = 0
.Lloop:
    cmpq %r12, %rbx
    jge .Ldone
    movq (%r13,%rbx,8), %rax   # data[i]
    incq (%r15,%rax,8)         # hist[data[i]]++
    incq %rbx
    jmp .Lloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
