    .file   "mm3.S"
    .globl  mm3
    .text
    .p2align 4
    .type   mm3, @function

mm3:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %r10
    push   %r11
    sub    $8, %rsp
    mov    %rsp, %rbp

    mov    %rdi, %r12
    mov    %rsi, %r13
    mov    %rdx, %r14
    mov    %rcx, %r15
    mov    %r8,  %rbx
    mov    %r9,  %r10
    mov    -88(%rbp), %r11
    mov    -96(%rbp), %rcx
    mov    -104(%rbp), %r8
    mov    -112(%rbp), %rdx
    mov    -120(%rbp), %rsi
    mov    -128(%rbp), %rdi

    xor    %rax, %rax
.L1_i:
    cmp    %r12, %rax
    jae    .L1_done
    xor    %rcx, %rcx
.L1_j:
    cmp    %r13, %rcx
    jae    .L1_ni
    xor    %rdx, %rdx
    xorpd  %xmm0, %xmm0
.L1_k:
    cmp    %r14, %rdx
    jae    .L1_st
    mov    %rax, %r10
    imul   %r14, %r10
    add    %rdx, %r10
    add    %r11, %r10
    movsd  (%r10), %xmm1
    mov    %rdx, %r10
    imul   %r13, %r10
    add    %rcx, %r10
    add    %rcx, %r10
    jmp    .L1_fix
.L1_fix:
    leave
    ret
    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
