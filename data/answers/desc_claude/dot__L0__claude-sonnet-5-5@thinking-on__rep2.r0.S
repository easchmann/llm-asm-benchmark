    .text
    .globl dot
    .type dot, @function
dot:
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xor     %eax, %eax
    mov     %rdi, %rcx
    and     $-4, %rcx
    jz      .Lreduce

.Lloop:
    movupd  (%rsi,%rax,8), %xmm2
    movupd  (%rdx,%rax,8), %xmm3
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    movupd  16(%rsi,%rax,8), %xmm4
    movupd  16(%rdx,%rax,8), %xmm5
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm1
    add     $4, %rax
    cmp     %rcx, %rax
    jb      .Lloop

.Lreduce:
    addpd   %xmm1, %xmm0
    movapd  %xmm0, %xmm2
    unpckhpd %xmm2, %xmm2
    addsd   %xmm2, %xmm0

.Ltail:
    cmp     %rdi, %rax
    jae     .Ldone
    movsd   (%rsi,%rax,8), %xmm2
    mulsd   (%rdx,%rax,8), %xmm2
    addsd   %xmm2, %xmm0
    inc     %rax
    jmp     .Ltail

.Ldone:
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
