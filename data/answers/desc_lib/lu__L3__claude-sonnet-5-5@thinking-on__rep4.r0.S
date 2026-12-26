    .text
    .globl lu
    .type lu, @function
lu:
    pushq   %rbx
    pushq   %r12
    xorl    %r8d, %r8d              # info
    xorl    %ecx, %ecx              # k
    movq    %rsi, %r9               # &A[k][0]
    leaq    (,%rdi,8), %rbx         # row stride in bytes
.Lk:
    cmpq    %rdi, %rcx
    jge     .Ldone
    vpcmpeqd %xmm5, %xmm5, %xmm5
    vpsrlq  $1, %xmm5, %xmm5        # abs mask
    movq    %rcx, %rax              # p = k
    movq    %rcx, %r10              # i = k
    leaq    (%r9,%rcx,8), %r11
    vmovsd  (%r11), %xmm0
    vandpd  %xmm5, %xmm0, %xmm0
.Lfind:
    incq    %r10
    addq    %rbx, %r11
    cmpq    %rdi, %r10
    jge     .Lfound
    vmovsd  (%r11), %xmm1
    vandpd  %xmm5, %xmm1, %xmm1
    vucomisd %xmm0, %xmm1
    jbe     .Lfind
    movq    %r10, %rax
    vmovapd %xmm1, %xmm0
    jmp     .Lfind
.Lfound:
    movq    %rax, (%rdx,%rcx,8)
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    jne     .Lnonzero
    jp      .Lnonzero
    testq   %r8, %r8
    jnz     .Lnext
    leaq    1(%rcx), %r8
    jmp     .Lnext
.Lnonzero:
    cmpq    %rcx, %rax
    je      .Lnoswap
    imulq   %rbx, %rax
    leaq    (%rsi,%rax), %r11       # &A[p][0]
    xorl    %r10d, %r10d
.Lswap:
    cmpq    %rbx, %r10
    jge     .Lnoswap
    vmovsd  (%r9,%r10), %xmm0
    vmovsd  (%r11,%r10), %xmm1
    vmovsd  %xmm1, (%r9,%r10)
    vmovsd  %xmm0, (%r11,%r10)
    addq    $8, %r10
    jmp     .Lswap
.Lnoswap:
    vmovsd  (%r9,%rcx,8), %xmm2     # pivot
    leaq    1(%rcx), %r10           # i = k+1
    leaq    (%r9,%rbx), %r11        # &A[i][0]
.Lirow:
    cmpq    %rdi, %r10
    jge     .Lnext
    vmovsd  (%r11,%rcx,8), %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rcx,8)
    vbroadcastsd %xmm0, %ymm3
    leaq    1(%rcx), %r12           # j = k+1
.Lvec:
    leaq    4(%r12), %rax
    cmpq    %rdi, %rax
    jg      .Lscal
    vmovupd (%r9,%r12,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd (%r11,%r12,8), %ymm6
    vsubpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%r11,%r12,8)
    addq    $4, %r12
    jmp     .Lvec
.Lscal:
    cmpq    %rdi, %r12
    jge     .Lrowdone
    vmovsd  (%r9,%r12,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  (%r11,%r12,8), %xmm6
    vsubsd  %xmm4, %xmm6, %xmm6
    vmovsd  %xmm6, (%r11,%r12,8)
    incq    %r12
    jmp     .Lscal
.Lrowdone:
    incq    %r10
    addq    %rbx, %r11
    jmp     .Lirow
.Lnext:
    incq    %rcx
    addq    %rbx, %r9
    jmp     .Lk
.Ldone:
    movq    %r8, %rax
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size lu, .-lu
    .section .note.GNU-stack,"",@progbits
