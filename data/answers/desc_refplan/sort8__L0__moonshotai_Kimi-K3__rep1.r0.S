    .text
    .globl  sort8
    .type   sort8, @function

# void sort8(long n, long *a)
#   rdi = n (positive multiple of 8), rsi = a
#
# Register map inside the group loop (elements 0..7):
#   0: rax   1: rcx   2: rdx   3: r8
#   4: r9    5: r10   6: r11   7: rbx
#   rbp = temporary; rbx/rbp are callee-saved (pushed/popped).
#   rdi = remaining group count (n >> 3)
#   rsi = pointer to current group, advanced by 64 bytes each iteration.

# Branchless signed compare-exchange of registers p and q.
# cmp does not get clobbered by cmov, so one comparison serves both moves.
.macro CMPEX p, q
    mov     \p, %rbp
    cmp     \q, \p
    cmovg   \q, \p
    cmovg   %rbp, \q
.endm

sort8:
    push    %rbx
    push    %rbp
    shr     $3, %rdi            # number of 8-element groups

.Lgroup:
    mov      0(%rsi), %rax      # load the 8 elements
    mov      8(%rsi), %rcx
    mov     16(%rsi), %rdx
    mov     24(%rsi), %r8
    mov     32(%rsi), %r9
    mov     40(%rsi), %r10
    mov     48(%rsi), %r11
    mov     56(%rsi), %rbx

    CMPEX   %rax, %rcx          # (0,1)
    CMPEX   %rdx, %r8           # (2,3)
    CMPEX   %r9,  %r10          # (4,5)
    CMPEX   %r11, %rbx          # (6,7)
    CMPEX   %rax, %rdx          # (0,2)
    CMPEX   %rcx, %r8           # (1,3)
    CMPEX   %r9,  %r11          # (4,6)
    CMPEX   %r10, %rbx          # (5,7)
    CMPEX   %rcx, %rdx          # (1,2)
    CMPEX   %r10, %r11          # (5,6)
    CMPEX   %rax, %r9           # (0,4)
    CMPEX   %r8,  %rbx          # (3,7)
    CMPEX   %rcx, %r10          # (1,5)
    CMPEX   %rdx, %r11          # (2,6)
    CMPEX   %rcx, %r9           # (1,4)
    CMPEX   %r8,  %r11          # (3,6)
    CMPEX   %rdx, %r9           # (2,4)
    CMPEX   %r8,  %r10          # (3,5)
    CMPEX   %r8,  %r9           # (3,4)

    mov     %rax,  0(%rsi)      # store the sorted group back
    mov     %rcx,  8(%rsi)
    mov     %rdx, 16(%rsi)
    mov     %r8,  24(%rsi)
    mov     %r9,  32(%rsi)
    mov     %r10, 40(%rsi)
    mov     %r11, 48(%rsi)
    mov     %rbx, 56(%rsi)

    add     $64, %rsi
    dec     %rdi
    jnz     .Lgroup

    pop     %rbp
    pop     %rbx
    ret
    .size   sort8, .-sort8
