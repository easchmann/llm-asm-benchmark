# sort8: sorts each group of 8 signed 64-bit longs in place.
#   void sort8(long n, long *a);   n is a positive multiple of 8
#
# Method: each group is held in 8 registers and sorted with a fixed
# 19-comparator sorting network (depth 6). Each compare-exchange uses
# cmov, so there are no data-dependent branches.

        .text
        .globl  sort8
        .type   sort8, @function

# CE x, y : afterwards x = min(x, y), y = max(x, y)   (signed)
# Clobbers r11 and flags.
        .macro  CE x, y
        mov     \x, %r11
        cmp     \y, \x          # flags from x - y
        cmovg   \y, \x          # if x > y: x = y  (min)
        cmovg   %r11, \y        # if x > y: y = old x (max)
        .endm

sort8:
        push    %rbx
        push    %r12

        mov     %rdi, %r12
        shr     $3, %r12        # r12 = number of groups = n / 8
        mov     %rsi, %rbx      # rbx = current group pointer
        test    %r12, %r12
        jz      2f

1:
        mov     (%rbx),  %rax
        mov     8(%rbx), %rcx
        mov     16(%rbx), %rdx
        mov     24(%rbx), %rsi
        mov     32(%rbx), %rdi
        mov     40(%rbx), %r8
        mov     48(%rbx), %r9
        mov     56(%rbx), %r10

        # Layer 1
        CE      %rax, %rdx
        CE      %rcx, %rsi
        CE      %rdi, %r9
        CE      %r8,  %r10
        # Layer 2
        CE      %rax, %rdi
        CE      %rcx, %r8
        CE      %rdx, %r9
        CE      %rsi, %r10
        # Layer 3
        CE      %rax, %rcx
        CE      %rdx, %rsi
        CE      %rdi, %r8
        CE      %r9,  %r10
        # Layer 4
        CE      %rdx, %rdi
        CE      %rsi, %r8
        # Layer 5
        CE      %rcx, %rdi
        CE      %rsi, %r9
        # Layer 6
        CE      %rcx, %rdx
        CE      %rsi, %rdi
        CE      %r8,  %r9

        mov     %rax, (%rbx)
        mov     %rcx, 8(%rbx)
        mov     %rdx, 16(%rbx)
        mov     %rsi, 24(%rbx)
        mov     %rdi, 32(%rbx)
        mov     %r8,  40(%rbx)
        mov     %r9,  48(%rbx)
        mov     %r10, 56(%rbx)

        add     $64, %rbx
        dec     %r12
        jnz     1b

2:
        pop     %r12
        pop     %rbx
        ret

        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
