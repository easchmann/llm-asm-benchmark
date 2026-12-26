    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    mov     %rdi, %rdx
    shl     $3, %rdx                # row stride in bytes
    xor     %r8d, %r8d              # j
    mov     %rsi, %r9               # pointer to row j
.Lj:
    cmp     %rdi, %r8
    jge     .Ldone
    xorps   %xmm3, %xmm3            # sum = 0
    xor     %ecx, %ecx
.Ld:
    cmp     %r8, %rcx
    jge     .Ldd
    movsd   (%r9,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm3
    inc     %rcx
    jmp     .Ld
.Ldd:
    movsd   (%r9,%r8,8), %xmm0
    subsd   %xmm3, %xmm0            # d = A[j][j] - sum
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lfail                  # not (d > 0), including NaN
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r9,%r8,8)
    lea     1(%r8), %r10            # i = j+1
    lea     (%r9,%rdx), %r11        # pointer to row i
.Li:
    cmp     %rdi, %r10
    jge     .Lnext
    xorps   %xmm3, %xmm3
    xor     %ecx, %ecx
.Lk:
    cmp     %r8, %rcx
    jge     .Lkd
    movsd   (%r11,%rcx,8), %xmm2
    mulsd   (%r9,%rcx,8), %xmm2
    addsd   %xmm2, %xmm3
    inc     %rcx
    jmp     .Lk
.Lkd:
    movsd   (%r11,%r8,8), %xmm1
    subsd   %xmm3, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%r11,%r8,8)
    inc     %r10
    add     %rdx, %r11
    jmp     .Li
.Lnext:
    inc     %r8
    add     %rdx, %r9
    jmp     .Lj
.Ldone:
    xor     %eax, %eax
    ret
.Lfail:
    lea     1(%r8), %rax
    ret
    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
