.text
.globl histogram
.type histogram, @function
histogram:
    # Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers
    movq %rdi, %r12    # n
    movq %rsi, %r13    # data
    movq %rdx, %r14    # nbins
    movq %rcx, %r15    # hist

    # Zero out hist array: rep stosq (nbins * 8 bytes)
    movq %r14, %rcx    # count = nbins
    movq %r15, %rdi    # destination = hist
    xorl %eax, %eax    # value = 0
    rep stosq

    # Main loop: for each element in data, increment histogram bin
    movq %r12, %rdx    # n
    testq %rdx, %rdx
    jz .Ldone

    movq %r13, %rsi    # data pointer

    # Process 4 elements per iteration for reduced loop overhead
.Lloop:
    cmpq $4, %rdx
    jb .Ltail
    movq (%rsi), %rax
    incq (%r15,%rax,8)
    movq 8(%rsi), %rax
    incq (%r15,%rax,8)
    movq 16(%rsi), %rax
    incq (%r15,%rax,8)
    movq 24(%rsi), %rax
    incq (%r15,%rax,8)
    addq $32, %rsi
    subq $4, %rdx
    jmp .Lloop

.Ltail:
    testq %rdx, %rdx
    jz .Ldone
.Ltail_loop:
    movq (%rsi), %rax
    incq (%r15,%rax,8)
    addq $8, %rsi
    decq %rdx
    jnz .Ltail_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret

.size histogram, .-histogram
