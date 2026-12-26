    .globl sort8
    .text
sort8:
    # rdi = n, rsi = a
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    xorl %eax, %eax              # g = 0

.Louter:
    cmpq %rdi, %rax
    jge .Ldone

    # rcx = a + g
    leaq (%rsi,%rax,8), %rcx

    # Load 8 longs from v into ymm0
    vmovdqu (%rcx), %ymm0

    # Process 19 comparator pairs
    leaq .LNET(%rip), %rdx
    xorl %r8d, %r8d              # c = 0

.Linner:
    # Get indices
    movslq (%rdx,%r8,4), %r9     # i0
    movslq 4(%rdx,%r8,4), %r10   # i1

    # Store ymm0 to stack for easy element access
    subq $32, %rsp
    vmovdqu %ymm0, (%rsp)

    # Load lo = v[i0], hi = v[i1]
    movq (%rsp,%r9,8), %r11      # lo
    movq (%rsp,%r10,8), %r12     # hi

    cmpq %r12, %r11
    jle .Lno_swap

    # swap: store hi at i0, lo at i1
    movq %r12, (%rsp,%r9,8)
    movq %r11, (%rsp,%r10,8)

.Lno_swap:
    # Reload ymm0 from stack
    vmovdqu (%rsp), %ymm0
    addq $32, %rsp

    # next comparator
    incl %r8d
    cmpl $19, %r8d
    jl .Linner

    vmovdqu %ymm0, (%rcx)
    addq $8, %rax
    jmp .Louter

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .rodata
.LNET:
    .long 0,1
    .long 2,3
    .long 4,5
    .long 6,7
    .long 0,2
    .long 1,3
    .long 4,6
    .long 5,7
    .long 1,2
    .long 5,6
    .long 0,4
    .long 3,7
    .long 1,5
    .long 2,6
    .long 1,4
    .long 3,6
    .long 2,4
    .long 3,5
    .long 3,4
