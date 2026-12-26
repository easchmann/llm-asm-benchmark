.text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rdi, %r12      # n
    movq %rsi, %r13      # sorted
    movq %rdx, %r14      # q
    movq %rcx, %r15      # keys
    testq %r14, %r14
    jz .Ldone
.Louter:
    movq (%r15), %rbx    # key
    xorl %eax, %eax      # lo = 0
    movq %r12, %r10      # hi = n
.Linner:
    cmpq %r10, %rax
    jge .Lstore
    movq %r10, %r11
    subq %rax, %r11
    shrq $1, %r11
    addq %rax, %r11      # mid = lo + (hi-lo)/2
    movq (%r13, %r11, 8), %rbp  # sorted[mid]
    leaq 1(%r11), %r9    # mid+1
    cmpq %rbx, %rbp
    cmovl %r9, %rax      # lo = mid+1 if sorted[mid] < key
    cmovge %r11, %r10    # hi = mid if sorted[mid] >= key
    jmp .Linner
.Lstore:
    movq %rax, (%r8)
    addq $8, %r15
    addq $8, %r8
    decq %r14
    jnz .Louter
.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size lower_bound, .-lower_bound
