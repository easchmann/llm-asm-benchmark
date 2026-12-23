    .text
    .globl sort8
    .type sort8, @function

# compare-exchange: x = min(x,y), y = max(x,y)
.macro CE x, y
    mov     \x, %rax
    cmp     \y, %rax
    cmovg   \y, \x
    cmovg   %rax, \y
.endm

sort8:
    test    %rdi, %rdi
    jle     .Ldone
    push    %r12
    push    %r13
    lea     (%rsi,%rdi,8), %rdi      # end pointer
.Lloop:
    mov     0(%rsi),  %rcx           # v0
    mov     8(%rsi),  %rdx           # v1
    mov     16(%rsi), %r8            # v2
    mov     24(%rsi), %r9            # v3
    mov     32(%rsi), %r10           # v4
    mov     40(%rsi), %r11           # v5
    mov     48(%rsi), %r12           # v6
    mov     56(%rsi), %r13           # v7

    CE %rcx, %rdx        # 0,1
    CE %r8,  %r9         # 2,3
    CE %r10, %r11        # 4,5
    CE %r12, %r13        # 6,7
    CE %rcx, %r8         # 0,2
    CE %rdx, %r9         # 1,3
    CE %r10, %r12        # 4,6
    CE %r11, %r13        # 5,7
    CE %rdx, %r8         # 1,2
    CE %r11, %r12        # 5,6
    CE %rcx, %r10        # 0,4
    CE %r9,  %r13        # 3,7
    CE %rdx, %r11        # 1,5
    CE %r8,  %r12        # 2,6
    CE %rdx, %r10        # 1,4
    CE %r9,  %r12        # 3,6
    CE %r8,  %r10        # 2,4
    CE %r9,  %r11        # 3,5
    CE %r9,  %r10        # 3,4

    mov     %rcx, 0(%rsi)
    mov     %rdx, 8(%rsi)
    mov     %r8,  16(%rsi)
    mov     %r9,  24(%rsi)
    mov     %r10, 32(%rsi)
    mov     %r11, 40(%rsi)
    mov     %r12, 48(%rsi)
    mov     %r13, 56(%rsi)
    add     $64, %rsi
    cmp     %rdi, %rsi
    jb      .Lloop
    pop     %r13
    pop     %r12
.Ldone:
    ret
    .size sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
