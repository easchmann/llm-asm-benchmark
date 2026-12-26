    .text
    .globl sort8
    .p2align 4

# Macro: compare-exchange two 64-bit signed values held in registers.
# %rbp is used as a scratch register. cmp sets flags once; the two
# conditional moves both fire only when p > q (cmov does not touch flags).
.macro CEX p, q
    mov  \p, %rbp
    cmp  \q, \p          # flags from p - q
    cmovg \q, \p         # p = q  if p > q
    cmovg %rbp, \q       # q = old p if p > q
.endm

# void sort8(long n, long *a)
# rdi = n (positive multiple of 8), rsi = a
sort8:
    push %rbx
    push %rbp
    mov  %rdi, %rax
    shr  $3, %rax        # number of groups (n / 8)
    mov  %rax, %rdi      # rdi = remaining group counter

.Lgroup:
    # Load the 8 elements of the current group.
    mov    (%rsi), %rax      # v[0]
    mov  8(%rsi), %rcx      # v[1]
    mov 16(%rsi), %rdx      # v[2]
    mov 24(%rsi), %r8       # v[3]
    mov 32(%rsi), %r9       # v[4]
    mov 40(%rsi), %r10      # v[5]
    mov 48(%rsi), %r11      # v[6]
    mov 56(%rsi), %rbx      # v[7]

    # Sorting network, 19 compare-exchanges in order.
    CEX %rax, %rcx          # (0,1)
    CEX %rdx, %r8           # (2,3)
    CEX %r9,  %r10          # (4,5)
    CEX %r11, %rbx          # (6,7)
    CEX %rax, %rdx          # (0,2)
    CEX %rcx, %r8           # (1,3)
    CEX %r9,  %r11          # (4,6)
    CEX %r10, %rbx          # (5,7)
    CEX %rcx, %rdx          # (1,2)
    CEX %r10, %r11          # (5,6)
    CEX %rax, %r9           # (0,4)
    CEX %r8,  %rbx          # (3,7)
    CEX %rcx, %r10          # (1,5)
    CEX %rdx, %r11          # (2,6)
    CEX %rcx, %r9           # (1,4)
    CEX %r8,  %r11          # (3,6)
    CEX %rdx, %r9           # (2,4)
    CEX %r8,  %r10          # (3,5)
    CEX %r8,  %r9           # (3,4)

    # Store the sorted group back.
    mov %rax,    (%rsi)
    mov %rcx,  8(%rsi)
    mov %rdx, 16(%rsi)
    mov %r8,  24(%rsi)
    mov %r9,  32(%rsi)
    mov %r10, 40(%rsi)
    mov %r11, 48(%rsi)
    mov %rbx, 56(%rsi)

    add $64, %rsi
    dec %rdi
    jne .Lgroup

    pop %rbp
    pop %rbx
    ret
