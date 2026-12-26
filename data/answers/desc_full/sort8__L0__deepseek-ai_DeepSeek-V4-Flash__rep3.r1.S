    .globl sort8
    .text
sort8:
    # rdi = n, rsi = a
    xorl %eax, %eax              # g = 0

.Louter:
    cmpq %rdi, %rax
    jge .Ldone

    # Load v = a + g (8 longs) into ymm0
    movq %rsi, %rcx
    addq %rax, %rcx              # rcx = a + g
    vmovdqu (%rcx), %ymm0

    # NET pairs: 19 pairs
    leaq .LNET(%rip), %rdx
    xorl %r8d, %r8d              # c = 0

.Linner:
    movslq (%rdx,%r8,4), %r9     # NET[c][0]
    movslq 4(%rdx,%r8,4), %r10   # NET[c][1]

    # Extract elements at indices r9 and r10 using vmovq + vpermq approach
    # For simplicity, we will extract both using vpermq + vmovq
    # Since we need full 64-bit values, we can use vpextrq only on XMM (low 128-bit)
    # So we'll store ymm0 to stack and use normal loads

    pushq %rbp
    movq %rsp, %rbp
    subq $64, %rsp
    vmovdqu %ymm0, (%rsp)        # save ymm0

    movq (%rsp,%r9,8), %r11      # lo = v[i0]
    movq (%rsp,%r10,8), %r12     # hi = v[i1]

    cmpq %r12, %r11
    jle .Lnext

    # Swap
    movq %r12, (%rsp,%r9,8)
    movq %r11, (%rsp,%r10,8)
    vmovdqu (%rsp), %ymm0        # reload ymm0

    addq $64, %rsp
    popq %rbp
    jmp .Lcontinue

.Lnext:
    addq $64, %rsp
    popq %rbp
    # do nothing (no swap)

.Lcontinue:
    incl %r8d
    cmpl $19, %r8d
    jl .Linner

    vmovdqu %ymm0, (%rcx)        # write back
    addq $8, %rax                # g += 8
    jmp .Louter

.Ldone:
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
