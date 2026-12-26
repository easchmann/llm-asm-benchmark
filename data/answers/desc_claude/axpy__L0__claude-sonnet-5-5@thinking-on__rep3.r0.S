    .text
    .globl axpy
    .type axpy, @function
axpy:
    movq    %rdi, %rcx
    shrq    $1, %rcx            # number of pairs
    jz      .Ltail
    unpcklpd %xmm0, %xmm0       # broadcast a into both lanes
    xorl    %eax, %eax          # byte offset
.Lloop:
    movupd  (%rsi,%rax), %xmm1
    mulpd   %xmm0, %xmm1
    movupd  (%rdx,%rax), %xmm2
    addpd   %xmm2, %xmm1
    movupd  %xmm1, (%rdx,%rax)
    addq    $16, %rax
    decq    %rcx
    jnz     .Lloop
    leaq    (%rsi,%rax), %rsi   # advance pointers past processed part
    leaq    (%rdx,%rax), %rdx
.Ltail:
    testb   $1, %dil
    jz      .Ldone
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rdx), %xmm1
    movsd   %xmm1, (%rdx)
.Ldone:
    ret
    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
