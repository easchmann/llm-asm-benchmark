    .text
    .globl  sort8
    .type   sort8, @function

# compare-exchange: x = min(x,y), y = max(x,y)  (signed)
.macro CS x, y
    mov     \x, %r12
    cmp     \y, \x
    cmovg   \y, \x
    cmovg   %r12, \y
.endm

sort8:
    push    %rbx
    push    %r12
    shr     $3, %rdi            # number of groups
    jz      .Ldone
    .p2align 4
.Lloop:
    mov     0(%rsi), %rax
    mov     8(%rsi), %rcx
    mov     16(%rsi), %rdx
    mov     24(%rsi), %r8
    mov     32(%rsi), %r9
    mov     40(%rsi), %r10
    mov     48(%rsi), %r11
    mov     56(%rsi), %rbx

    # e0=rax e1=rcx e2=rdx e3=r8 e4=r9 e5=r10 e6=r11 e7=rbx
    # layer 1
    CS      %rax, %rcx          # 0,1
    CS      %rdx, %r8           # 2,3
    CS      %r9,  %r10          # 4,5
    CS      %r11, %rbx          # 6,7
    # layer 2
    CS      %rax, %rdx          # 0,2
    CS      %rcx, %r8           # 1,3
    CS      %r9,  %r11          # 4,6
    CS      %r10, %rbx          # 5,7
    # layer 3
    CS      %rcx, %rdx          # 1,2
    CS      %r10, %r11          # 5,6
    # layer 4
    CS      %rax, %r9           # 0,4
    CS      %rcx, %r10          # 1,5
    CS      %rdx, %r11          # 2,6
    CS      %r8,  %rbx          # 3,7
    # layer 5
    CS      %rdx, %r9           # 2,4
    CS      %r8,  %r10          # 3,5
    # layer 6
    CS      %rcx, %rdx          # 1,2
    CS      %r8,  %r9           # 3,4
    CS      %r10, %r11          # 5,6

    mov     %rax, 0(%rsi)
    mov     %rcx, 8(%rsi)
    mov     %rdx, 16(%rsi)
    mov     %r8,  24(%rsi)
    mov     %r9,  32(%rsi)
    mov     %r10, 40(%rsi)
    mov     %r11, 48(%rsi)
    mov     %rbx, 56(%rsi)

    add     $64, %rsi
    dec     %rdi
    jnz     .Lloop
.Ldone:
    pop     %r12
    pop     %rbx
    ret
    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
