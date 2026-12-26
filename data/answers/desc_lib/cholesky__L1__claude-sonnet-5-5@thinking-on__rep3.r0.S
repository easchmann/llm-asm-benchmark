    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    xor     %r8d, %r8d              # j = 0
    mov     %rsi, %r9               # pointer to row j
    lea     (,%rdi,8), %r11         # row stride in bytes
.Lj:
    cmp     %rdi, %r8
    jge     .Ldone
    xorpd   %xmm3, %xmm3            # sum = 0
    xor     %ecx, %ecx
.Lk1:
    cmp     %r8, %rcx
    jge     .Lk1d
    movsd   (%r9,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm3
    inc     %rcx
    jmp     .Lk1
.Lk1d:
    movsd   (%r9,%r8,8), %xmm0
    subsd   %xmm3, %xmm0            # d
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lfail                  # not (d > 0), including NaN
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r9,%r8,8)
    mov     %r9, %r10               # pointer to row i (advanced below)
    lea     1(%r8), %rdx            # i = j+1
.Li:
    cmp     %rdi, %rdx
    jge     .Linext
    add     %r11, %r10
    xorpd   %xmm3, %xmm3
    xor     %ecx, %ecx
.Lk2:
    cmp     %r8, %rcx
    jge     .Lk2d
    movsd   (%r10,%rcx,8), %xmm2
    mulsd   (%r9,%rcx,8), %xmm2
    addsd   %xmm2, %xmm3
    inc     %rcx
    jmp     .Lk2
.Lk2d:
    movsd   (%r10,%r8,8), %xmm1
    subsd   %xmm3, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10,%r8,8)
    inc     %rdx
    jmp     .Li
.Linext:
    add     %r11, %r9
    inc     %r8
    jmp     .Lj
.Ldone:
    xor     %eax, %eax
    ret
.Lfail:
    lea     1(%r8), %rax
    ret
    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
