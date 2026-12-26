    .text
    .globl mm2
    .type mm2, @function
mm2:
    movq    8(%rsp), %r10        # B
    movq    16(%rsp), %r11       # C
    movq    24(%rsp), %rax       # D
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Phase 1: tmp = alpha * A * B
    xorl    %ebx, %ebx
    movq    %r8, %r12            # tmp row ptr
    movq    %r9, %r13            # A row ptr
.L1i:
    cmpq    %rdi, %rbx
    jge     .Lphase2
    xorps   %xmm3, %xmm3
    xorl    %ebp, %ebp
.L1z:
    cmpq    %rsi, %rbp
    jge     .L1zd
    movsd   %xmm3, (%r12,%rbp,8)
    incq    %rbp
    jmp     .L1z
.L1zd:
    xorl    %r14d, %r14d         # k
    movq    %r10, %r15           # B row ptr
.L1k:
    cmpq    %rdx, %r14
    jge     .L1kd
    movsd   (%r13,%r14,8), %xmm2
    mulsd   %xmm0, %xmm2
    xorl    %ebp, %ebp
.L1j:
    cmpq    %rsi, %rbp
    jge     .L1jd
    movsd   (%r15,%rbp,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   (%r12,%rbp,8), %xmm3
    movsd   %xmm3, (%r12,%rbp,8)
    incq    %rbp
    jmp     .L1j
.L1jd:
    leaq    (%r15,%rsi,8), %r15
    incq    %r14
    jmp     .L1k
.L1kd:
    leaq    (%r12,%rsi,8), %r12
    leaq    (%r13,%rdx,8), %r13
    incq    %rbx
    jmp     .L1i

    # Phase 2: D = beta*D + tmp*C
.Lphase2:
    xorl    %ebx, %ebx
    movq    %rax, %r12           # D row ptr
    movq    %r8, %r13            # tmp row ptr
.L2i:
    cmpq    %rdi, %rbx
    jge     .Ldone
    xorl    %ebp, %ebp
.L2s:
    cmpq    %rcx, %rbp
    jge     .L2sd
    movsd   (%r12,%rbp,8), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, (%r12,%rbp,8)
    incq    %rbp
    jmp     .L2s
.L2sd:
    xorl    %r14d, %r14d         # j
    movq    %r11, %r15           # C row ptr
.L2j:
    cmpq    %rsi, %r14
    jge     .L2jd
    movsd   (%r13,%r14,8), %xmm2
    xorl    %ebp, %ebp
.L2l:
    cmpq    %rcx, %rbp
    jge     .L2ld
    movsd   (%r15,%rbp,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   (%r12,%rbp,8), %xmm3
    movsd   %xmm3, (%r12,%rbp,8)
    incq    %rbp
    jmp     .L2l
.L2ld:
    leaq    (%r15,%rcx,8), %r15
    incq    %r14
    jmp     .L2j
.L2jd:
    leaq    (%r12,%rcx,8), %r12
    leaq    (%r13,%rsi,8), %r13
    incq    %rbx
    jmp     .L2i
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
