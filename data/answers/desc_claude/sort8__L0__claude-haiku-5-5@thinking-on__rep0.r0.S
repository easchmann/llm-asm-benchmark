# void sort8(long n, long *a);
# Sorts each consecutive group of 8 longs in place using a fixed
# 19-comparator sorting network. Branchless (cmov-based).
#
# Register use:
#   rbx  = current group pointer (callee-saved, preserved)
#   r12  = remaining element count (callee-saved, preserved)
#   rax, rcx, rdx, rsi, rdi, r8, r9, r10 = 8 group values
#   r11  = temporary for compare-exchange

    .text
    .globl  sort8
    .type   sort8, @function

# CE p, q : enforce p <= q (signed). Clobbers r11, flags.
#   mov  p, r11        ; r11 = p
#   cmp  p-vs-q       ; flags = p - q
#   cmovg q, p         ; if p > q: p = q   (min goes to p)
#   cmovg r11, q       ; if p > q: q = old p (max goes to q)
    .macro CE p, q
        mov     \p, %r11
        cmp     \q, \p
        cmovg   \q, \p
        cmovg   %r11, \q
    .endm

sort8:
    push    %rbx
    push    %r12

    mov     %rsi, %rbx              # rbx = a
    mov     %rdi, %r12              # r12 = n

    test    %r12, %r12
    jle     .Ldone

.Lgroup:
    # Load 8 values v[0..7]
    mov     0(%rbx),  %rax
    mov     8(%rbx),  %rcx
    mov     16(%rbx), %rdx
    mov     24(%rbx), %rsi
    mov     32(%rbx), %rdi
    mov     40(%rbx), %r8
    mov     48(%rbx), %r9
    mov     56(%rbx), %r10

    # 19-comparator network (indices mapped to registers):
    # 0=rax 1=rcx 2=rdx 3=rsi 4=rdi 5=r8 6=r9 7=r10
    CE      %rax, %rcx              # (0,1)
    CE      %rdx, %rsi              # (2,3)
    CE      %rdi, %r8               # (4,5)
    CE      %r9,  %r10              # (6,7)
    CE      %rax, %rdx              # (0,2)
    CE      %rcx, %rsi              # (1,3)
    CE      %rdi, %r9               # (4,6)
    CE      %r8,  %r10              # (5,7)
    CE      %rcx, %rdx              # (1,2)
    CE      %r8,  %r9               # (5,6)
    CE      %rax, %rdi              # (0,4)
    CE      %rsi, %r10              # (3,7)
    CE      %rcx, %r8               # (1,5)
    CE      %rdx, %r9               # (2,6)
    CE      %rcx, %rdi              # (1,4)
    CE      %rsi, %r9               # (3,6)
    CE      %rdx, %rdi              # (2,4)
    CE      %rsi, %r8               # (3,5)
    CE      %rsi, %rdi              # (3,4)

    # Store back
    mov     %rax, 0(%rbx)
    mov     %rcx, 8(%rbx)
    mov     %rdx, 16(%rbx)
    mov     %rsi, 24(%rbx)
    mov     %rdi, 32(%rbx)
    mov     %r8,  40(%rbx)
    mov     %r9,  48(%rbx)
    mov     %r10, 56(%rbx)

    add     $64, %rbx
    sub     $8,  %r12
    jg      .Lgroup

.Ldone:
    pop     %r12
    pop     %rbx
    ret

    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
