    .text
    .globl lu
    .type lu, @function
lu:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    xorl    %r9d, %r9d              # info
    xorl    %r8d, %r8d              # k
    leaq    (,%rdi,8), %rcx         # row stride in bytes
    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm7             # abs mask
.Lk:
    cmpq    %rdi, %r8
    jge     .Ldone
    movq    %r8, %rax
    imulq   %rcx, %rax
    leaq    (%rsi,%rax), %r10       # &A[k][0]
    leaq    (%r10,%r8,8), %r11      # &A[k][k]
    movsd   (%r11), %xmm0
    andpd   %xmm7, %xmm0
    movq    %r8, %rax               # p = k
    leaq    1(%r8), %rbx            # i = k+1
    leaq    (%r11,%rcx), %r12       # &A[i][k]
.Ls:
    cmpq    %rdi, %rbx
    jge     .Lsd
    movsd   (%r12), %xmm1
    andpd   %xmm7, %xmm1
    ucomisd %xmm0, %xmm1
    jbe     .Lskip
    movapd  %xmm1, %xmm0
    movq    %rbx, %rax
.Lskip:
    addq    %rcx, %r12
    incq    %rbx
    jmp     .Ls
.Lsd:
    movq    %rax, (%rdx,%r8,8)
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp      .Lnz
    je      .Lzero
.Lnz:
    cmpq    %r8, %rax
    je      .Lnoswap
    movq    %rax, %r13
    imulq   %rcx, %r13
    addq    %rsi, %r13              # &A[p][0]
    xorl    %ebx, %ebx
.Lsw:
    cmpq    %rdi, %rbx
    jge     .Lnoswap
    movsd   (%r10,%rbx,8), %xmm1
    movsd   (%r13,%rbx,8), %xmm2
    movsd   %xmm2, (%r10,%rbx,8)
    movsd   %xmm1, (%r13,%rbx,8)
    incq    %rbx
    jmp     .Lsw
.Lnoswap:
    movsd   (%r11), %xmm1           # pivot
    leaq    1(%r8), %rbx
    leaq    (%r11,%rcx), %r12
.Ldv:
    cmpq    %rdi, %rbx
    jge     .Lupd
    movsd   (%r12), %xmm2
    divsd   %xmm1, %xmm2
    movsd   %xmm2, (%r12)
    addq    %rcx, %r12
    incq    %rbx
    jmp     .Ldv
.Lzero:
    testq   %r9, %r9
    jnz     .Lupd
    leaq    1(%r8), %r9
.Lupd:
    movq    %rdi, %rax
    subq    %r8, %rax               # n-k
    leaq    1(%r8), %rbx
    leaq    (%r11,%rcx), %r12       # &A[i][k]
.Lui:
    cmpq    %rdi, %rbx
    jge     .Lnext
    movsd   (%r12), %xmm1           # l
    movl    $1, %r13d
.Luj:
    cmpq    %rax, %r13
    jge     .Luid
    movsd   (%r11,%r13,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   (%r12,%r13,8), %xmm3
    subsd   %xmm2, %xmm3
    movsd   %xmm3, (%r12,%r13,8)
    incq    %r13
    jmp     .Luj
.Luid:
    addq    %rcx, %r12
    incq    %rbx
    jmp     .Lui
.Lnext:
    incq    %r8
    jmp     .Lk
.Ldone:
    movq    %r9, %rax
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size lu, .-lu
    .section .note.GNU-stack,"",@progbits
