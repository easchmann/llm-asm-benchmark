    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    xorl    %r8d, %r8d              # j = 0
.Lj_loop:
    cmpq    %rdi, %r8
    jge     .Ldone
    movq    %r8, %rax
    imulq   %rdi, %rax              # j*n
    leaq    (%rsi,%rax,8), %r11     # &A[j*n]
    movsd   (%r11,%r8,8), %xmm0     # d = A[j][j]
    xorl    %ecx, %ecx
.Ld_loop:
    cmpq    %r8, %rcx
    jge     .Ld_done
    movsd   (%r11,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Ld_loop
.Ld_done:
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0            # d > 0 ?
    ja      .Lpos
    leaq    1(%r8), %rax
    ret
.Lpos:
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r11,%r8,8)
    leaq    1(%r8), %r9             # i = j+1
.Li_loop:
    cmpq    %rdi, %r9
    jge     .Li_done
    movq    %r9, %rax
    imulq   %rdi, %rax
    leaq    (%rsi,%rax,8), %r10     # &A[i*n]
    movsd   (%r10,%r8,8), %xmm1     # s
    xorl    %ecx, %ecx
.Ls_loop:
    cmpq    %r8, %rcx
    jge     .Ls_done
    movsd   (%r10,%rcx,8), %xmm2
    mulsd   (%r11,%rcx,8), %xmm2
    subsd   %xmm2, %xmm1
    incq    %rcx
    jmp     .Ls_loop
.Ls_done:
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10,%r8,8)
    incq    %r9
    jmp     .Li_loop
.Li_done:
    incq    %r8
    jmp     .Lj_loop
.Ldone:
    xorl    %eax, %eax
    ret
    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
