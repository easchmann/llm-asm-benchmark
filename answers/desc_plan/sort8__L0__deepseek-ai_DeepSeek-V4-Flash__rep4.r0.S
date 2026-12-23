.globl sort8
.type sort8, @function
sort8:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = n, rsi = a
    movq %rdi, %r13
    shlq $3, %r13          # r13 = n * 8 (byte limit)
    xorq %r12, %r12        # byte offset g*8

.Lloop:
    cmpq %r13, %r12
    jge .Lend

    # load 8 longs into rax, rbx, rcx, rdx, r8, r9, r10, r11
    movq (%rsi, %r12), %rax
    movq 8(%rsi, %r12), %rbx
    movq 16(%rsi, %r12), %rcx
    movq 24(%rsi, %r12), %rdx
    movq 32(%rsi, %r12), %r8
    movq 40(%rsi, %r12), %r9
    movq 48(%rsi, %r12), %r10
    movq 56(%rsi, %r12), %r11

    # --- sorting network: 19 compare-exchange steps ---

    # (0,1)
    cmpq %rbx, %rax
    jle .Lskip0
    xchgq %rax, %rbx
.Lskip0:

    # (2,3)
    cmpq %rdx, %rcx
    jle .Lskip1
    xchgq %rcx, %rdx
.Lskip1:

    # (4,5)
    cmpq %r9, %r8
    jle .Lskip2
    xchgq %r8, %r9
.Lskip2:

    # (6,7)
    cmpq %r11, %r10
    jle .Lskip3
    xchgq %r10, %r11
.Lskip3:

    # (0,2)
    cmpq %rcx, %rax
    jle .Lskip4
    xchgq %rax, %rcx
.Lskip4:

    # (1,3)
    cmpq %rdx, %rbx
    jle .Lskip5
    xchgq %rbx, %rdx
.Lskip5:

    # (4,6)
    cmpq %r10, %r8
    jle .Lskip6
    xchgq %r8, %r10
.Lskip6:

    # (5,7)
    cmpq %r11, %r9
    jle .Lskip7
    xchgq %r9, %r11
.Lskip7:

    # (1,2)
    cmpq %rcx, %rbx
    jle .Lskip8
    xchgq %rbx, %rcx
.Lskip8:

    # (5,6)
    cmpq %r10, %r9
    jle .Lskip9
    xchgq %r9, %r10
.Lskip9:

    # (0,4)
    cmpq %r8, %rax
    jle .Lskip10
    xchgq %rax, %r8
.Lskip10:

    # (3,7)
    cmpq %r11, %rdx
    jle .Lskip11
    xchgq %rdx, %r11
.Lskip11:

    # (1,5)
    cmpq %r9, %rbx
    jle .Lskip12
    xchgq %rbx, %r9
.Lskip12:

    # (2,6)
    cmpq %r10, %rcx
    jle .Lskip13
    xchgq %rcx, %r10
.Lskip13:

    # (1,4)
    cmpq %r8, %rbx
    jle .Lskip14
    xchgq %rbx, %r8
.Lskip14:

    # (3,6)
    cmpq %r10, %rdx
    jle .Lskip15
    xchgq %rdx, %r10
.Lskip15:

    # (2,4)
    cmpq %r8, %rcx
    jle .Lskip16
    xchgq %rcx, %r8
.Lskip16:

    # (3,5)
    cmpq %r9, %rdx
    jle .Lskip17
    xchgq %rdx, %r9
.Lskip17:

    # (3,4)
    cmpq %r8, %rdx
    jle .Lskip18
    xchgq %rdx, %r8
.Lskip18:

    # store back
    movq %rax, (%rsi, %r12)
    movq %rbx, 8(%rsi, %r12)
    movq %rcx, 16(%rsi, %r12)
    movq %rdx, 24(%rsi, %r12)
    movq %r8, 32(%rsi, %r12)
    movq %r9, 40(%rsi, %r12)
    movq %r10, 48(%rsi, %r12)
    movq %r11, 56(%rsi, %r12)

    addq $64, %r12
    jmp .Lloop

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size sort8, .-sort8
