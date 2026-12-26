.globl histogram
.text
histogram:
    push %r12
    push %r13

    movq %rdi, %r10      # n
    movq %rsi, %r11      # data
    movq %rdx, %r12      # nbins
    movq %rcx, %r13      # hist

    # zero hist array using rep stosq
    movq %r13, %rdi
    movq %r12, %rcx
    xorl %eax, %eax
    rep stosq

    # counting loop
    xorq %rax, %rax      # i = 0
    testq %r10, %r10
    jz .Ldone
.Lloop:
    movq (%r11,%rax,8), %rdx   # rdx = data[i]
    incq (%r13,%rdx,8)         # hist[rdx]++
    incq %rax
    cmpq %r10, %rax
    jne .Lloop
.Ldone:
    pop %r13
    pop %r12
    ret
