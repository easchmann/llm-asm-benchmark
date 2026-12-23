    .text
    .globl spmv
    .type spmv, @function

spmv:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r12      # r12 = nrows
    mov    %rdx, %r13      # r13 = rowptr
    mov    %rcx, %r14      # r14 = col
    mov    %r8,  %r15      # r15 = val
    mov    %r9,  %rbx      # rbx = x
    mov    %r10, %r11      # r11 = y

    xor    %r13d, %r13d    # r13 = i (row index)
    test   %r12, %r12
    jle    .Lspmv_done

.Lspmv_outer:
    lea    (%r13, %r13, 8), %r9
    mov    (%r9), %rax
    mov    8(%r9), %rcx
    xorpd  %xmm0, %xmm0
    mov    %rax, %r8

.Lspmv_inner:
    cmp    %rcx, %r8
    jae    .Lspmv_inner_end
    mov    (%r14, %r8, 8), %r9
    movsd  (%rbx, %r9, 8), %xmm1
    movsd  (%r15, %r8, 8), %xmm2
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    inc    %r8
    jmp    .Lspmv_inner

.Lspmv_inner_end:
    movsd  %xmm0, (%r11, %r13, 8)
    inc    %r13
    cmp    %r12, %r13
    jl     .Lspmv_outer

.Lspmv_done:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size spmv, . - spmv
    .section .note.GNU-stack,"",@progbits
