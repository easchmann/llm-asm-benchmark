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
    push   %r10

    mov    %rdi, %r12      # r12 = nrows
    mov    %rdx, %r13      # r13 = rowptr
    mov    %rcx, %r14      # r14 = col
    mov    %r8,  %r15      # r15 = val
    mov    %r9,  %rbx      # rbx = x
    mov    [rbp+16], %r10  # r10 = y

    xor    %r11, %r11      # r11 = i
    test   %r12, %r12
    jle    .Lspmv_done

.Louter:
    lea    (%r13, %r11, 8), %r9
    mov    (%r9), %rax
    mov    8(%r9), %rcx
    xorpd  %xmm0, %xmm0
    mov    %rax, %r8

.Linner:
    cmp    %rcx, %r8
    jae    .Linner_end
    mov    (%r14, %r8, 8), %r9
    movsd  (%rbx, %r9, 8), %xmm1
    movsd  (%r15, %r8, 8), %xmm2
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    inc    %r8
    jmp    .Linner

.Linner_end:
    movsd  %xmm0, (%r10, %r11, 8)
    inc    %r11
    cmp    %r12, %r11
    jl     .Louter

.Lspmv_done:
    pop    %r10
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size spmv, . - spmv
    .section .note.GNU-stack,"",@progbits
