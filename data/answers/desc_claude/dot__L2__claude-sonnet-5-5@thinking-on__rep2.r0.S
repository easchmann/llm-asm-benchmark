    .text
    .globl dot
    .type dot, @function
dot:
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    movq    %rdi, %rcx
    shrq    $2, %rcx
    jz      .Ltail_setup
    xorq    %rax, %rax
.Lloop4:
    movupd  (%rsi,%rax,8), %xmm2
    movupd  16(%rsi,%rax,8), %xmm3
    movupd  (%rdx,%rax,8), %xmm4
    movupd  16(%rdx,%rax,8), %xmm5
    mulpd   %xmm4, %xmm2
    mulpd   %xmm5, %xmm3
    addpd   %xmm2, %xmm0
    addpd   %xmm3, %xmm1
    addq    $4, %rax
    decq    %rcx
    jnz     .Lloop4
    jmp     .Lreduce
.Ltail_setup:
    xorq    %rax, %rax
.Lreduce:
    addpd   %xmm1, %xmm0
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    cmpq    %rdi, %rax
    jge     .Ldone
.Ltail:
    movsd   (%rsi,%rax,8), %xmm2
    mulsd   (%rdx,%rax,8), %xmm2
    addsd   %xmm2, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Ltail
.Ldone:
    ret
    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
