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
    push   %r8
    push   %r9
    sub    $16, %rsp
    mov    %rsp, %rbp

    mov    %rdi, %r12        # ni
    mov    %rsi, %r13        # nj
    mov    %rdx, %r14        # nk
    mov    %rcx, %r15        # nl
    mov    %r8,  %rbx        # nm
    mov    %r9,  %r10        # E
    mov    96(%rsp),  %r11   # A
    mov    104(%rsp), %rcx   # B
    mov    112(%rsp), %r8    # F
    mov    120(%rsp), %r9    # C
    mov    128(%rsp), %rdx   # D
    mov    136(%rsp), %rsi   # G

    # E = A * B: E[i,j] = sum_k A[i,k] * B[k,j]
    xor    %rax, %rax
.L1_i:
    cmp    %r12, %rax
    jae    .L1_done_i
    xor    %rdx, %rdx
.L1_j:
    cmp    %r13, %rdx
    jae    .L1_done_j
    xor    %rcx, %rcx
    xorpd  %xmm0, %xmm0
.L1_k:
    cmp    %r14, %rcx
    jae    .L1_done_k
    mov    %rax, %r10
    imul   %r14, %r10
    add    %rcx, %r10
    add    %r11, %r10
    movsd  (%r10), %xmm1
    mov    %rcx, %r10
    imul   %r13, %r10
    add    %rdx, %r10
    add    %rcx, %r10
    jmp    .L1_fix
.L1_fix:
    leave
    ret
    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
