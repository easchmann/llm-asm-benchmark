    .text
    .globl sort8
    .type  sort8, @function
sort8:
    # Save callee-saved registers (rbx and r12-r15 are used below)
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # n -> %r12, a -> %rsi
    movq    %rdi, %r12
    movq    %rsi, %rsi

    xorq    %rcx, %rcx   # g = 0

.Lloop:
    cmpq    %r12, %rcx
    jge     .Ldone

    # c = 0
    movl    $1, %edx
    xorl    %ebp, %ebp

.Lcmp:
    cmpl    $19, %ebp
    jge     .Lnext

    # lo = v[NET[c][0]], hi = v[NET[c][1]]
    movslq  NET0(%rip,%rbp,4), %rbx      # NET[c][0]
    movslq  NET1(%rip,%rbp,4), %r13      # NET[c][1]
    movq    (%rsi,%rbx,8), %r14          # lo
    movq    (%rsi,%r13,8), %r15          # hi
    cmpq    %r15, %r14
    jle     .Lnoswap
    movq    %r15, (%rsi,%rbx,8)
    movq    %r14, (%rsi,%r13,8)
.Lnoswap:
    incl    %ebp
    jmp     .Lcmp

.Lnext:
    addq    $8, %rcx
    addq    $64, %rsi
    jmp     .Lloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 16
NET0:
    .long 0, 2, 4, 6, 0, 1, 4, 5, 1, 5, 0, 3, 1, 2, 1, 3, 2, 3, 3
NET1:
    .long 1, 3, 5, 7, 2, 3, 6, 7, 2, 6, 4, 7, 5, 6, 4, 6, 4, 5, 4
