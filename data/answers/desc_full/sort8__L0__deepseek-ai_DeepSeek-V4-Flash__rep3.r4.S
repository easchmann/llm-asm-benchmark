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
    # Get indices into r9, r10
    movslq (%rdx,%r8,4), %r9     # i0
    movslq 4(%rdx,%r8,4), %r10   # i1

    # Save r9, r10 to locals? No, we can use rbx, rbp for these
    # Keep indices in rbx=lo_idx, rbp=hi_idx
    movq %r9, %rbx
    movq %r10, %rbp

    # Extract lo and hi from ymm0 using vextractf128 and vpextrq
    # Since indices are 0-7, we can use vpermq or just vpextrq
    # Actually easier: use vpextrq for each index
    # We'll do a simpler approach - store ymm0 to stack once per group
    # and access elements from there. But we need to be careful with rsp.

    # Use a fixed stack allocation for a temp buffer
    # Allocate 32 bytes once outside inner loop
    # Let's restructure to avoid rsp changes in inner loop

    # Instead of pushing/popping each time, let's use a register-based approach
    # For each comparator, we need elements at positions i0, i1
    # We can use vpermq to swap/rearrange, but simplest is to use vpextrq

    # r9 = i0, r10 = i1
    # Use vpextrq to get element at index r9
    # But vpextrq needs immediate, so we can't use variable index directly
    # So we need to store to stack

    # Restructure: allocate temp storage once
    subq $32, %rsp
    vmovdqu %ymm0, (%rsp)

    # lo = v[i0]
    movq (%rsp,%rbx,8), %r11     # lo (r11)
    # hi = v[i1]
    movq (%rsp,%rbp,8), %r12     # hi (r12, but r12 is callee-saved!)

    # Save r11, r12 to our own callee-saved regs
    # No, r12 is callee-saved, we already saved it. But we're using it here
    # This is fine since we've already pushed it.

    cmpq %r12, %r11
    jle .Lno_swap

    # swap: store hi at i0, lo at i1
    movq %r12, (%rsp,%rbx,8)
    movq %r11, (%rsp,%rbp,8)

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
