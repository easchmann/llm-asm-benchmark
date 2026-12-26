    .code64
    .section .text
    .globl histogram
    .type histogram, @function
    .size histogram, . - histogram

histogram:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = data
    movq %rdx, %r14        # r14 = nbins
    movq %rcx, %r15        # r15 = hist

    # --- Zero histogram: nbins * 8 bytes ---
    movq %r15, %rdi
    movq %r14, %rcx
    xorl %eax, %eax
    rep stosq

    # --- Main loop: unroll by 4 ---
    movq %r12, %rcx
    shrq $2, %rcx          # rcx = n / 4
    movq %r12, %rax
    andq $3, %rax          # rax = n % 4

    testq %rcx, %rcx
    jz .Ltail

.Lmain_loop:
    movq  (%r13), %r8
    movq  8(%r13), %r9
    movq 16(%r13), %r10
    movq 24(%r13), %r11
    incq  (%r15, %r8, 8)
    incq  (%r15, %r9, 8)
    incq  (%r15, %r10, 8)
    incq  (%r15, %r11, 8)
    addq $32, %r13
    decq %rcx
    jnz  .Lmain_loop

.Ltail:
    testq %rax, %rax
    jz .Ldone

.Ltail_loop:
    movq  (%r13), %r8
    incq  (%r15, %r8, 8)
    addq $8, %r13
    decq %rax
    jnz  .Ltail_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret
