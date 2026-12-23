.globl scal
.text
.type scal, @function

scal:
    # rdi = n, rsi = x, xmm0 = a
    # Use only caller-saved registers: rax, rcx, rdx, rsi, rdi, r8-r11

    # Compute n/4 and n%4
    movq %rdi, %rax
    xorl %edx, %edx
    movq $4, %rcx
    divq %rcx              # rax = n/4, rdx = n%4
    movq %rax, %r10        # r10 = full vector iterations
    movq %rdx, %r11        # r11 = remainder

    # Broadcast scalar a to 4 doubles in YMM1
    vbroadcastsd %xmm0, %ymm1

    # Vector loop: process 4 elements per iteration
    xorl %ecx, %ecx        # rcx = element index (increments by 4)
    testq %r10, %r10
    jz .Lremainder

.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm2   # load 4 doubles
    vmulpd  %ymm1, %ymm2, %ymm2    # multiply by a
    vmovupd %ymm2, (%rsi,%rcx,8)   # store back
    addq $4, %rcx
    cmpq %r10, %rcx
    jl .Lvector_loop

.Lremainder:
    testq %r11, %r11
    jz .Ldone

    # rcx = element index after vector loop = 4 * (n/4)
    # byte offset = rcx * 8
    movq %rcx, %rax
    shlq $3, %rax
    addq %rsi, %rax        # rax = address of remainder start

    xorl %r8d, %r8d        # r8 = loop index for remainder
.Lrem_loop:
    movsd (%rax,%r8,8), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rax,%r8,8)
    incq %r8
    cmpq %r11, %r8
    jl .Lrem_loop

.Ldone:
    ret

.size scal, .-scal
.section .note.GNU-stack,"",@progbits
