.section .rodata
.align 8
.Lsix:
    .double 6.0
.Lone_eighth:
    .double 0.125

.text
.globl heat3d

.macro UPDATE input, output
    # input: register holding base pointer of input array
    # output: register holding base pointer of output array
    movq $1, %r8
.Li_\@:
    cmpq %r11, %r8
    jg .Lend_\@
    movq $1, %r9
.Lj_\@:
    cmpq %r11, %r9
    jg .Lnext_i_\@
    movq $1, %r10
.Lk_\@:
    cmpq %r11, %r10
    jg .Lnext_j_\@

    # offset = i*n2 + j*n + k
    movq %r8, %rax
    imulq %rbx, %rax            # i*n2
    movq %r9, %rbp
    imulq %r13, %rbp            # j*n
    addq %rbp, %rax
    addq %r10, %rax             # rax = offset

    # byte offset = offset * 8
    leaq (,%rax,8), %rbp        # rbp = offset*8

    # load current value
    movq \input, %rdi
    addq %rbp, %rdi             # rdi = &input[offset]
    movsd (%rdi), %xmm0         # current

    # left neighbour (offset-1)
    movsd -8(%rdi), %xmm1
    # right neighbour (offset+1)
    movsd 8(%rdi), %xmm2

    # down neighbour (j-1) : offset - n
    movq %r13, %rsi
    shlq $3, %rsi               # rsi = n*8
    movq %rdi, %rax
    subq %rsi, %rax
    movsd (%rax), %xmm3

    # up neighbour (j+1) : offset + n
    movq %rdi, %rax
    addq %rsi, %rax
    movsd (%rax), %xmm4

    # back neighbour (i-1) : offset - n2
    movq %rbx, %rsi
    shlq $3, %rsi               # rsi = n2*8
    movq %rdi, %rax
    subq %rsi, %rax
    movsd (%rax), %xmm5

    # front neighbour (i+1) : offset + n2
    movq %rdi, %rax
    addq %rsi, %rax
    movsd (%rax), %xmm6

    # sum of the six neighbours
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1          # xmm1 = sum

    # 6.0 * current
    movsd .Lsix(%rip), %xmm2
    mulsd %xmm0, %xmm2          # xmm2 = 6*current

    # sum - 6*current
    subsd %xmm2, %xmm1

    # * 0.125
    mulsd .Lone_eighth(%rip), %xmm1

    # + current
    addsd %xmm0, %xmm1          # result

    # store to output
    movq \output, %rax
    addq %rbp, %rax             # &output[offset]
    movsd %xmm1, (%rax)

    # increment k
    incq %r10
    jmp .Lk_\@

.Lnext_j_\@:
    incq %r9
    jmp .Lj_\@

.Lnext_i_\@:
    incq %r8
    jmp .Li_\@

.Lend_\@:
.endm

heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12     # tsteps
    movq %rsi, %r13     # n
    movq %rdx, %r14     # A
    movq %rcx, %r15     # B

    # n2 = n * n
    movq %r13, %rax
    imulq %r13, %rax
    movq %rax, %rbx     # rbx = n2

    # limit = n - 2
    leaq -2(%r13), %r11 # r11 = n-2

    testq %r12, %r12
    jz .Ldone

.Ltloop:
    # pass 1: A -> B
    movq %r14, %rdx
    movq %r15, %rcx
    UPDATE %rdx, %rcx

    # pass 2: B -> A
    movq %r15, %rdx
    movq %r14, %rcx
    UPDATE %rdx, %rcx

    decq %r12
    jnz .Ltloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
