    .text
    .globl histogram
    .type histogram, @function
histogram:
    pushq %r12
    pushq %r13

    movq %rdi, %r12          # n
    movq %rcx, %r13          # hist base

    # Zero hist[0..nbins-1]
    movq %rcx, %rdi          # destination = hist
    movq %rdx, %rcx          # count = nbins
    xorl %eax, %eax          # value = 0
    rep stosq

    # Count occurrences
    xorl %eax, %eax          # i = 0
.Lloop:
    cmpq %r12, %rax
    jae .Ldone
    movq (%rsi,%rax,8), %rcx
    incq (%r13,%rcx,8)
    incq %rax
    jmp .Lloop
.Ldone:
    popq %r13
    popq %r12
    ret
.size histogram, .-histogram
