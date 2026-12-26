    .text
    .globl heat3d
heat3d:
    # save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq %rdi, %r12        # tsteps
    movq %rsi, %r13        # n
    movq %rdx, %r14        # A base
    movq %rcx, %r15        # B base

    # n^2
    movq %r13, %rax
    imulq %r13, %rax
    movq %rax, %rbp        # n^2

    # limit = n-2
    leaq -2(%r13), %r8

    # constant 0.125
    movsd .LC0(%rip), %xmm15

    # t loop counter
    xorq %r9, %r9

.Ltloop:
    cmpq %r12, %r9
    jge .Ldone

    # pass 1: B = update(A)
    # source = %r14 (A), dest = %r15 (B)
    UPDATE %r14, %r15

    # pass 2: A = update(B)
    # source = %r15 (B), dest = %r14 (A)
    UPDATE %r15, %r14

    incq %r9
    jmp .Ltloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# Macro: one update sweep, computes dst from src.
# Uses only caller-saved registers and rbx, rbp which we have saved.
.macro UPDATE src, dst
    # i loop
    movq $1, %r10
1:
    cmpq %r8, %r10
    jg 2f
    # base_i = i * n^2
    movq %r10, %rax
    imulq %rbp, %rax
    # j loop
    movq $1, %r11
3:
    cmpq %r8, %r11
    jg 4f
    # base_ij = base_i + j*n
    movq %r11, %rcx
    imulq %r13, %rcx
    addq %rax, %rcx
    # k loop
    movq $1, %rbx
5:
    cmpq %r8, %rbx
    jg 6f
    # byte offset = (base_ij + k) * 8
    movq %rcx, %rdx
    addq %rbx, %rdx
    shlq $3, %rdx
    # source pointer = src + offset
    leaq (\src, %rdx), %rsi
    # load center A[i][j][k]
    movsd (%rsi), %xmm0
    # load neighbors: i+1, i-1, j+1, j-1, k+1, k-1
    # i+1: offset + n^2
    movq %rbp, %rax
    shlq $3, %rax
    movsd (%rsi, %rax), %xmm1
    # i-1
    movq %rsi, %rdi
    subq %rax, %rdi
    movsd (%rdi), %xmm2
    # j+1: offset + n
    movq %r13, %rax
    shlq $3, %rax
    movsd (%rsi, %rax), %xmm3
    # j-1
    movq %rsi, %rdi
    subq %rax, %rdi
    movsd (%rdi), %xmm4
    # k+1, k-1
    movsd 8(%rsi), %xmm5
    movsd -8(%rsi), %xmm6
    # sum = n1+n2+n3+n4+n5+n6
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1
    # t = sum + 2*center
    movaps %xmm0, %xmm2
    addsd %xmm0, %xmm2
    addsd %xmm1, %xmm2
    # result = t * 0.125
    mulsd %xmm15, %xmm2
    # store to dest
    movq %rdx, %rax
    addq \dst, %rax
    movsd %xmm2, (%rax)
    # next k
    incq %rbx
    jmp 5b
6:
    incq %r11
    jmp 3b
4:
    incq %r10
    jmp 1b
2:
.endm

    .section .rodata
.LC0:
    .double 0.125
