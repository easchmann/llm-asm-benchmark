# void sort8(long n, long *a)
# Sorts each consecutive group of 8 signed 64-bit longs in place.
# Batcher odd-even merge sort network for 8 inputs (19 comparators),
# implemented with branchless cmov compare-exchange.

    .text
    .globl sort8
    .type  sort8, @function

# CE lo, hi : ensures lo <= hi (signed). Clobbers %r12 (temp).
# Flags from cmp are preserved across the mov and both cmovs.
    .macro CE lo, hi
    mov   \lo, %r12
    cmp   \hi, \lo          # flags = lo - hi
    cmovg \hi, \lo          # if lo > hi: lo = hi (min)
    cmovg %r12, \hi         # if lo > hi: hi = old lo (max)
    .endm

sort8:
    push  %rbx
    push  %r12

    mov   %rdi, %rdi
    shr   $3, %rdi          # rdi = number of 8-element groups
    jz    .Ldone

.Lgroup:
    mov   (%rsi),  %rax     # a[0]
    mov   8(%rsi), %rbx     # a[1]
    mov   16(%rsi), %rcx    # a[2]
    mov   24(%rsi), %rdx    # a[3]
    mov   32(%rsi), %r8     # a[4]
    mov   40(%rsi), %r9     # a[5]
    mov   48(%rsi), %r10    # a[6]
    mov   56(%rsi), %r11    # a[7]

    # Layer 1
    CE    %rax, %rbx
    CE    %rcx, %rdx
    CE    %r8,  %r9
    CE    %r10, %r11

    # Layer 2
    CE    %rax, %rcx
    CE    %rbx, %rdx
    CE    %r8,  %r10
    CE    %r9,  %r11
    CE    %rbx, %rcx
    CE    %r9,  %r10

    # Layer 3
    CE    %rax, %r8
    CE    %rbx, %r9
    CE    %rcx, %r10
    CE    %rdx, %r11

    # Layer 4
    CE    %rcx, %r8
    CE    %rdx, %r9

    # Layer 5
    CE    %rbx, %rcx
    CE    %rdx, %r8
    CE    %r9,  %r10

    mov   %rax, (%rsi)
    mov   %rbx, 8(%rsi)
    mov   %rcx, 16(%rsi)
    mov   %rdx, 24(%rsi)
    mov   %r8,  32(%rsi)
    mov   %r9,  40(%rsi)
    mov   %r10, 48(%rsi)
    mov   %r11, 56(%rsi)

    add   $64, %rsi
    dec   %rdi
    jnz   .Lgroup

.Ldone:
    pop   %r12
    pop   %rbx
    ret

    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
