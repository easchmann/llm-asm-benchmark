# void sort8(long n, long *a)
# Sorts each consecutive group of 8 longs in place (n is a positive multiple of 8).
# Uses an optimal 19-comparator sorting network with branch-free cmov compare-exchange.
#
# Register use:
#   rdi  -> n (consumed up front), then reused as value register
#   rsi  -> current group pointer
#   rbx  -> end pointer (saved)
#   r12  -> scratch for compare-exchange (saved)
#   rax, rcx, rdx, rdi, r8, r9, r10, r11 -> the 8 values of the group

        .text
        .globl  sort8
        .type   sort8, @function

# CE lo, hi : enforce lo <= hi (signed). Uses r12 as temp. Flags are preserved across cmov.
        .macro  CE lo, hi
        mov     \lo, %r12
        cmp     \hi, \lo            # flags = lo - hi
        cmovg   \hi, \lo            # if lo > hi: lo = hi  (min)
        cmovg   %r12, \hi           # if lo > hi: hi = old lo (max)
        .endm

sort8:
        push    %rbx
        push    %r12

        mov     %rdi, %rbx          # rbx = n
        shr     $3, %rbx            # rbx = number of groups
        test    %rbx, %rbx
        jz      .Ldone
        shl     $6, %rbx            # rbx = bytes covered by all groups
        add     %rsi, %rbx          # rbx = end pointer

.Lloop:
        mov     0(%rsi),  %rax
        mov     8(%rsi),  %rcx
        mov     16(%rsi), %rdx
        mov     24(%rsi), %rdi
        mov     32(%rsi), %r8
        mov     40(%rsi), %r9
        mov     48(%rsi), %r10
        mov     56(%rsi), %r11

        # Layer 1
        CE      %rax, %rdx          # (0,2)
        CE      %rcx, %rdi          # (1,3)
        CE      %r8,  %r10          # (4,6)
        CE      %r9,  %r11          # (5,7)

        # Layer 2
        CE      %rax, %r8           # (0,4)
        CE      %rcx, %r9           # (1,5)
        CE      %rdx, %r10          # (2,6)
        CE      %rdi, %r11          # (3,7)

        # Layer 3
        CE      %rax, %rcx          # (0,1)
        CE      %rdx, %rdi          # (2,3)
        CE      %r8,  %r9           # (4,5)
        CE      %r10, %r11          # (6,7)

        # Layer 4
        CE      %rdx, %r8           # (2,4)
        CE      %rdi, %r9           # (3,5)

        # Layer 5
        CE      %rcx, %r8           # (1,4)
        CE      %rdi, %r10          # (3,6)

        # Layer 6
        CE      %rcx, %rdx          # (1,2)
        CE      %rdi, %r8           # (3,4)
        CE      %r9,  %r10          # (5,6)

        mov     %rax, 0(%rsi)
        mov     %rcx, 8(%rsi)
        mov     %rdx, 16(%rsi)
        mov     %rdi, 24(%rsi)
        mov     %r8,  32(%rsi)
        mov     %r9,  40(%rsi)
        mov     %r10, 48(%rsi)
        mov     %r11, 56(%rsi)

        add     $64, %rsi
        cmp     %rbx, %rsi
        jb      .Lloop

.Ldone:
        pop     %r12
        pop     %rbx
        ret

        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
