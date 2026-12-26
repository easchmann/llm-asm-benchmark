/* histogram: count occurrences of values 0..nbins-1 in data */
.globl histogram
histogram:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save arguments in callee-saved registers */
    movq %rdi, %r12       # r12 = n
    movq %rsi, %r13       # r13 = data
    movq %rdx, %r14       # r14 = nbins
    movq %rcx, %r15       # r15 = hist

    /* Zero out hist (nbins 8‑byte slots) */
    movq %r14, %rcx       # count = nbins
    xorl %eax, %eax       # value = 0
    movq %r15, %rdi       # dest = hist
    rep stosq             # clear hist

    /* Loop over data elements */
    xorl %ebx, %ebx       # i = 0
    testq %r12, %r12
    jle .Ldone            # if n <= 0, skip

.Lloop:
    movq (%r13, %rbx, 8), %rax   # load data[i]
    incq (%r15, %rax, 8)         # hist[data[i]]++
    incq %rbx
    cmpq %r12, %rbx
    jl .Lloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
