    .text
    .globl  sort8
    .type   sort8, @function

# void sort8(long n, long *a)
#   rdi = n (positive multiple of 8), rsi = a
#
# Register mapping for v[0..7]:
#   v0=rax v1=rcx v2=rdx v3=r8 v4=r9 v5=r10 v6=r11 v7=rbx
#   temp = rbp

    .macro CSWAP lo, hi
    mov     \lo, %rbp
    cmp     \hi, \lo          # flags from lo - hi
    cmovg   \hi, \lo          # if lo > hi: lo = hi
    cmovg   %rbp, \hi         #             hi = old lo
    .endm

sort8:
    push    %rbx
    push    %rbp
    test    %rdi, %rdi
    jle     .Ldone
.Lloop:
    mov     0(%rsi),  %rax
    mov     8(%rsi),  %rcx
    mov     16(%rsi), %rdx
    mov     24(%rsi), %r8
    mov     32(%rsi), %r9
    mov     40(%rsi), %r10
    mov     48(%rsi), %r11
    mov     56(%rsi), %rbx

    CSWAP   %rax, %rcx        # 0,1
    CSWAP   %rdx, %r8         # 2,3
    CSWAP   %r9,  %r10        # 4,5
    CSWAP   %r11, %rbx        # 6,7
    CSWAP   %rax, %rdx        # 0,2
    CSWAP   %rcx, %r8         # 1,3
    CSWAP   %r9,  %r11        # 4,6
    CSWAP   %r10, %rbx        # 5,7
    CSWAP   %rcx, %rdx        # 1,2
    CSWAP   %r10, %r11        # 5,6
    CSWAP   %rax, %r9         # 0,4
    CSWAP   %r8,  %rbx        # 3,7
    CSWAP   %rcx, %r10        # 1,5
    CSWAP   %rdx, %r11        # 2,6
    CSWAP   %rcx, %r9         # 1,4
    CSWAP   %r8,  %r11        # 3,6
    CSWAP   %rdx, %r9         # 2,4
    CSWAP   %r8,  %r10        # 3,5
    CSWAP   %r8,  %r9         # 3,4

    mov     %rax, 0(%rsi)
    mov     %rcx, 8(%rsi)
    mov     %rdx, 16(%rsi)
    mov     %r8,  24(%rsi)
    mov     %r9,  32(%rsi)
    mov     %r10, 40(%rsi)
    mov     %r11, 48(%rsi)
    mov     %rbx, 56(%rsi)

    add     $64, %rsi
    sub     $8, %rdi
    jg      .Lloop
.Ldone:
    pop     %rbp
    pop     %rbx
    ret

    .size   sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
