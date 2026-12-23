    .section .rodata
    .align 8
.Lc025:
    .double 0.25
.Lc0125:
    .double 0.125

    .text
    .globl heat3d
    .type heat3d, @function

.macro UPDATE src, dst
    # loops over i, j, k from 1 to n-2 inclusive
    movq $1, %r8            # i = 1
.L_i_loop_\@:
    cmpq %rbp, %r8          # i < n-1 ?
    jge .L_i_end_\@
    movq $1, %r9            # j = 1
.L_j_loop_\@:
    cmpq %rbp, %r9          # j < n-1 ?
    jge .L_j_end_\@
    # r11 = i * n^2
    movq %r8, %r11
    imulq %rbx, %r11
    # r12 = j * n
    movq %r9, %r12
    imulq %r13, %r12

    # load constants 0.25 and 0.125 (keep them in xmm8, xmm9)
    movsd .Lc025(%rip), %xmm8
    movsd .Lc0125(%rip), %xmm9

    movq $1, %r10           # k = 1
.L_k_loop_\@:
    cmpq %rbp, %r10         # k < n-1 ?
    jge .L_k_end_\@

    # idx = i*n^2 + j*n + k
    leaq (%r11,%r12), %rax
    addq %r10, %rax

    # src_ptr = src + idx*8, dst_ptr = dst + idx*8
    leaq (%\src,%rax,8), %rsi
    leaq (%\dst,%rax,8), %rdi

    # center value
    movsd (%rsi), %xmm0

    # left / right along k
    movsd -8(%rsi), %xmm1
    movsd 8(%rsi), %xmm2

    # offsets for j and i neighbors
    movq %r13, %rdx
    shlq $3, %rdx           # rdx = n*8
    movq %rbx, %rcx
    shlq $3, %rcx           # rcx = n^2*8

    # j_left and j_right
    movq %rsi, %rax
    subq %rdx, %rax
    movsd (%rax), %xmm3
    movq %rsi, %rax
    addq %rdx, %rax
    movsd (%rax), %xmm4

    # i_left and i_right
    movq %rsi, %rax
    subq %rcx, %rax
    movsd (%rax), %xmm5
    movq %rsi, %rax
    addq %rcx, %rax
    movsd (%rax), %xmm6

    # sum of six neighbours
    addsd %xmm2, %xmm1      # xmm1 = left+right
    addsd %xmm4, %xmm3      # xmm3 = j_left+j_right
    addsd %xmm6, %xmm5      # xmm5 = i_left+i_right
    addsd %xmm3, %xmm1      # xmm1 = left+right + j_left+j_right
    addsd %xmm5, %xmm1      # xmm1 = sum of all neighbours

    # new = 0.25*center + 0.125*sum
    movapd %xmm8, %xmm10
    mulsd %xmm0, %xmm10     # xmm10 = 0.25*center
    movapd %xmm9, %xmm11
    mulsd %xmm1, %xmm11     # xmm11 = 0.125*sum
    addsd %xmm11, %xmm10    # xmm10 = new value
    movsd %xmm10, (%rdi)

    incq %r10
    jmp .L_k_loop_\@
.L_k_end_\@:
    incq %r9
    jmp .L_j_loop_\@
.L_j_end_\@:
    incq %r8
    jmp .L_i_loop_\@
.L_i_end_\@:
.endm

heat3d:
    # save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp           # allocate stack slot for tsteps

    movq %rdi, (%rsp)       # store tsteps
    movq %rsi, %r13         # n
    movq %rdx, %r14         # A
    movq %rcx, %r15         # B

    # rbx = n^2
    movq %r13, %rax
    imulq %r13, %rax
    movq %rax, %rbx

    # rbp = n-1
    leaq -1(%r13), %rbp

    # t loop counter
    xorl %r10d, %r10d
.Lt_loop:
    cmpq (%rsp), %r10       # t < tsteps ?
    jge .Ldone

    # B = f(A)
    UPDATE %r14, %r15
    # A = f(B)
    UPDATE %r15, %r14

    incq %r10
    jmp .Lt_loop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
