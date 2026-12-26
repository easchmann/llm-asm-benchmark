.globl scal
.text
.type scal, @function

scal:
    # rdi = n, rsi = x, xmm0 = a
    # Save callee-saved registers we use
    pushq %rbx
    pushq %rbp
    pushq %r12

    # Compute n/4 and n%4 using integer division
    movq %rdi, %rax
    xorl %edx, %edx
    movq $4, %rcx
    divq %rcx
    movq %rax, %rbp        # rbp = full vector iterations
    movq %rdx, %rbx        # rbx = remainder

    # Broadcast scalar a to YMM1
    vbroadcastsd %xmm0, %ymm1

    # Vector loop: process 4 doubles per iteration
    xorl %ecx, %ecx        # rcx = loop index
    testq %rbp, %rbp
    jz .Lremainder

.Lvector_loop:
    # address = x + rcx * 32 (4 doubles * 8 bytes)
    movq %rcx, %rax
    shlq $5, %rax          # *32
    vmovupd (%rsi,%rax), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rax)
    incq %rcx
    cmpq %rbp, %rcx
    jl .Lvector_loop

.Lremainder:
    testq %rbx, %rbx
    jz .Ldone

    # Compute byte offset for remainder start = rbp * 32
    movq %rbp, %rax
    shlq $5, %rax
    addq %rsi, %rax        # rax = address of first remainder element

    xorl %r8d, %r8d
.Lrem_loop:
    movsd (%rax,%r8,8), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rax,%r8,8)
    incq %r8
    cmpq %rbx, %r8
    jl .Lrem_loop

.Ldone:
    # Restore callee-saved registers
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size scal, .-scal
.section .note.GNU-stack,"",@progbits
