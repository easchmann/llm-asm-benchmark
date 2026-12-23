    .text
    .globl dot
    .type dot, @function
dot:
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    movq    %rdi, %rcx
    shrq    $2, %rcx            # number of 4-element blocks
    jz      .Ltail_setup
    xorq    %rax, %rax          # byte offset
.Lloop4:
    movupd  (%rsi,%rax), %xmm2
    movupd  16(%rsi,%rax), %xmm3
    movupd  (%rdx,%rax), %xmm4
    movupd  16(%rdx,%rax), %xmm5
    mulpd   %xmm4, %xmm2
    mulpd   %xmm5, %xmm3
    addpd   %xmm2, %xmm0
    addpd   %xmm3, %xmm1
    addq    $32, %rax
    decq    %rcx
    jnz     .Lloop4
    addq    %rax, %rsi
    addq    %rax, %rdx
.Ltail_setup:
    addpd   %xmm1, %xmm0
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1
    addsd   %xmm1, %xmm0        # horizontal sum in xmm0 low
    andq    $3, %rdi            # remaining elements
    jz      .Ldone
.Ltail:
    movsd   (%rsi), %xmm2
    mulsd   (%rdx), %xmm2
    addsd   %xmm2, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Ltail
.Ldone:
    ret
    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
