    .text
    .globl sort8
    .type sort8, @function

# Compare-exchange: afterwards \x <= \y (signed 64-bit)
.macro CE x, y
    mov     \x, %rbp
    cmp     \y, \x
    cmovg   \y, \x
    cmovg   %rbp, \y
.endm

# void sort8(long n, long *a)
#   rdi = n (positive multiple of 8), rsi = a
sort8:
    push    %rbx
    push    %rbp
    shr     $3, %rdi            # number of groups
    jz      .Ldone
.Lloop:
    mov     0(%rsi),  %rax      # v0
    mov     8(%rsi),  %rcx      # v1
    mov     16(%rsi), %rdx      # v2
    mov     24(%rsi), %r8       # v3
    mov     32(%rsi), %r9       # v4
    mov     40(%rsi), %r10      # v5
    mov     48(%rsi), %r11      # v6
    mov     56(%rsi), %rbx      # v7

    # layer 1: (0,2),(1,3),(4,6),(5,7)
    CE %rax, %rdx
    CE %rcx, %r8
    CE %r9,  %r11
    CE %r10, %rbx
    # layer 2: (0,4),(1,5),(2,6),(3,7)
    CE %rax, %r9
    CE %rcx, %r10
    CE %rdx, %r11
    CE %r8,  %rbx
    # layer 3: (0,1),(2,3),(4,5),(6,7)
    CE %rax, %rcx
    CE %rdx, %r8
    CE %r9,  %r10
    CE %r11, %rbx
    # layer 4: (2,4),(3,5)
    CE %rdx, %r9
    CE %r8,  %r10
    # layer 5: (1,4),(3,6)
    CE %rcx, %r9
    CE %r8,  %r11
    # layer 6: (1,2),(3,4),(5,6)
    CE %rcx, %rdx
    CE %r8,  %r9
    CE %r10, %r11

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
    pop     %rbp
    pop     %rbx
    ret

    .size sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
