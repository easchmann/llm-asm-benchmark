    .text
    .globl sort8
    .type sort8, @function

# Compare-exchange: afterwards \x <= \y. Uses %r12 as scratch.
.macro CE x, y
    mov     \x, %r12
    cmp     \y, \x
    cmovg   \y, \x
    cmovg   %r12, \y
.endm

sort8:
    test    %rdi, %rdi
    jle     .Ldone_noreg
    push    %rbx
    push    %r12
    lea     (%rsi,%rdi,8), %rdi        # end pointer

.Lloop:
    mov     0(%rsi),  %rax             # v0
    mov     8(%rsi),  %rcx             # v1
    mov     16(%rsi), %rdx             # v2
    mov     24(%rsi), %rbx             # v3
    mov     32(%rsi), %r8              # v4
    mov     40(%rsi), %r9              # v5
    mov     48(%rsi), %r10             # v6
    mov     56(%rsi), %r11             # v7

    CE %rax, %rcx      # 0,1
    CE %rdx, %rbx      # 2,3
    CE %r8,  %r9       # 4,5
    CE %r10, %r11      # 6,7
    CE %rax, %rdx      # 0,2
    CE %rcx, %rbx      # 1,3
    CE %r8,  %r10      # 4,6
    CE %r9,  %r11      # 5,7
    CE %rcx, %rdx      # 1,2
    CE %r9,  %r10      # 5,6
    CE %rax, %r8       # 0,4
    CE %rbx, %r11      # 3,7
    CE %rcx, %r9       # 1,5
    CE %rdx, %r10      # 2,6
    CE %rcx, %r8       # 1,4
    CE %rbx, %r10      # 3,6
    CE %rdx, %r8       # 2,4
    CE %rbx, %r9       # 3,5
    CE %rbx, %r8       # 3,4

    mov     %rax, 0(%rsi)
    mov     %rcx, 8(%rsi)
    mov     %rdx, 16(%rsi)
    mov     %rbx, 24(%rsi)
    mov     %r8,  32(%rsi)
    mov     %r9,  40(%rsi)
    mov     %r10, 48(%rsi)
    mov     %r11, 56(%rsi)

    add     $64, %rsi
    cmp     %rdi, %rsi
    jb      .Lloop

    pop     %r12
    pop     %rbx
.Ldone_noreg:
    ret

    .size sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
