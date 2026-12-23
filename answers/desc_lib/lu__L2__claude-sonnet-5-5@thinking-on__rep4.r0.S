    .text
    .globl lu
    .type lu, @function
lu:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    xorl    %eax, %eax              # info = 0
    movq    %rdi, %r9
    shlq    $3, %r9                 # row stride in bytes
    xorl    %r8d, %r8d              # k = 0
    movq    %rsi, %r10              # pointer to row k
    vpcmpeqd %xmm5, %xmm5, %xmm5
    vpsrlq  $1, %xmm5, %xmm5        # abs mask
.Lk:
    cmpq    %rdi, %r8
    jge     .Ldone
    leaq    (%r10,%r8,8), %rbx      # &A[k][k]
    vmovsd  (%rbx), %xmm0
    vandpd  %xmm5, %xmm0, %xmm0
    movq    %r8, %r12               # p = k
    movq    %r8, %rcx
    movq    %rbx, %r11
.Lfind:
    incq    %rcx
    cmpq    %rdi, %rcx
    jge     .Lfdone
    addq    %r9, %r11
    vmovsd  (%r11), %xmm1
    vandpd  %xmm5, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    jae     .Lfind
    movq    %rcx, %r12
    vmovapd %xmm1, %xmm0
    jmp     .Lfind
.Lfdone:
    movq    %r12, (%rdx,%r8,8)
    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm0
    jne     .Lnz
    jp      .Lnz
    testq   %rax, %rax
    jnz     .Lnext
    leaq    1(%r8), %rax
    jmp     .Lnext
.Lnz:
    cmpq    %r8, %r12
    je      .Lnoswap
    movq    %r12, %r13
    imulq   %r9, %r13
    addq    %rsi, %r13
    xorl    %ecx, %ecx
.Lsw:
    vmovsd  (%r10,%rcx,8), %xmm1
    vmovsd  (%r13,%rcx,8), %xmm2
    vmovsd  %xmm2, (%r10,%rcx,8)
    vmovsd  %xmm1, (%r13,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lsw
.Lnoswap:
    vmovsd  (%rbx), %xmm4           # pivot
    movq    %r10, %r13
    leaq    1(%r8), %r14            # i = k+1
.Li:
    cmpq    %rdi, %r14
    jge     .Lnext
    addq    %r9, %r13
    vmovsd  (%r13,%r8,8), %xmm1
    vdivsd  %xmm4, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%r8,8)
    vbroadcastsd %xmm1, %ymm3
    leaq    1(%r8), %rcx            # j = k+1
.Lj4:
    leaq    4(%rcx), %r11
    cmpq    %rdi, %r11
    jg      .Ljtail
    vmovupd (%r10,%rcx,8), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd (%r13,%rcx,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rcx,8)
    addq    $4, %rcx
    jmp     .Lj4
.Ljtail:
    cmpq    %rdi, %rcx
    jge     .Linext
    vmovsd  (%r10,%rcx,8), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  (%r13,%rcx,8), %xmm2
    vsubsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rcx,8)
    incq    %rcx
    jmp     .Ljtail
.Linext:
    incq    %r14
    jmp     .Li
.Lnext:
    incq    %r8
    addq    %r9, %r10
    jmp     .Lk
.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size lu, .-lu
    .section .note.GNU-stack,"",@progbits
