    .text
    .globl lu
    .type lu, @function
lu:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    xorl    %r9d, %r9d              # info
    xorl    %r8d, %r8d              # k
    movq    %rdi, %r10
    shlq    $3, %r10                # row stride in bytes
    pcmpeqd %xmm5, %xmm5
    psrlq   $1, %xmm5               # abs mask
.Lk:
    cmpq    %rdi, %r8
    jge     .Ldone
    movq    %r8, %rax               # p = k
    movq    %r8, %rcx
    imulq   %r10, %rcx              # k*stride
    leaq    (%rsi,%rcx), %rbx       # &A[k][0]
    leaq    (%rbx,%r8,8), %r11      # &A[k][k]
    movsd   (%r11), %xmm0
    andpd   %xmm5, %xmm0
    leaq    1(%r8), %r12
    movq    %r11, %r13
.Lsearch:
    cmpq    %rdi, %r12
    jge     .Lsearchdone
    addq    %r10, %r13
    movsd   (%r13), %xmm1
    andpd   %xmm5, %xmm1
    ucomisd %xmm0, %xmm1
    jbe     .Lnoupd
    movapd  %xmm1, %xmm0
    movq    %r12, %rax
.Lnoupd:
    incq    %r12
    jmp     .Lsearch
.Lsearchdone:
    movq    %rax, (%rdx,%r8,8)
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp      .Lnonzero
    jne     .Lnonzero
    testq   %r9, %r9
    jne     .Lnext
    leaq    1(%r8), %r9
    jmp     .Lnext
.Lnonzero:
    cmpq    %r8, %rax
    je      .Lnoswap
    movq    %rax, %rcx
    imulq   %r10, %rcx
    addq    %rsi, %rcx              # &A[p][0]
    xorl    %r12d, %r12d
.Lswap:
    cmpq    %rdi, %r12
    jge     .Lnoswap
    movsd   (%rbx,%r12,8), %xmm1
    movsd   (%rcx,%r12,8), %xmm2
    movsd   %xmm2, (%rbx,%r12,8)
    movsd   %xmm1, (%rcx,%r12,8)
    incq    %r12
    jmp     .Lswap
.Lnoswap:
    movsd   (%rbx,%r8,8), %xmm3     # pivot
    leaq    1(%r8), %r12            # i
    movq    %rbx, %r13
.Lrow:
    cmpq    %rdi, %r12
    jge     .Lnext
    addq    %r10, %r13
    movsd   (%r13,%r8,8), %xmm1
    divsd   %xmm3, %xmm1
    movsd   %xmm1, (%r13,%r8,8)
    vbroadcastsd %xmm1, %ymm2
    leaq    1(%r8), %r14            # j
.Lvec:
    leaq    4(%r14), %rax
    cmpq    %rdi, %rax
    jg      .Ltail
    vmovupd (%rbx,%r14,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%r13,%r14,8), %ymm6
    vsubpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%r13,%r14,8)
    movq    %rax, %r14
    jmp     .Lvec
.Ltail:
    cmpq    %rdi, %r14
    jge     .Lrowdone
    movsd   (%rbx,%r14,8), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   (%r13,%r14,8), %xmm6
    subsd   %xmm4, %xmm6
    movsd   %xmm6, (%r13,%r14,8)
    incq    %r14
    jmp     .Ltail
.Lrowdone:
    incq    %r12
    jmp     .Lrow
.Lnext:
    vzeroupper
    incq    %r8
    jmp     .Lk
.Ldone:
    movq    %r9, %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size lu, .-lu
    .section .note.GNU-stack,"",@progbits
