    .text
    .globl sort8
    .type sort8, @function

# void sort8(long n, long *a)
# Sort each consecutive group of 8 elements ascending, in place.
# n is a positive multiple of 8.

sort8:
    # rdi = n, rsi = a
    xor     %rcx, %rcx              # i = 0

loop_start:
    cmp     %rdi, %rcx
    jge     done

    # Load 8 longs from a[i] into registers
    mov     (%rsi, %rcx, 8), %rax
    mov     8(%rsi, %rcx, 8), %rbx
    mov     16(%rsi, %rcx, 8), %rdx
    mov     24(%rsi, %rcx, 8), %r8
    mov     32(%rsi, %rcx, 8), %r9
    mov     40(%rsi, %rcx, 8), %r10
    mov     48(%rsi, %rcx, 8), %r11
    mov     56(%rsi, %rcx, 8), %r12

    # Sorting network for 8 elements (optimal 19 compare-exchanges)
    # Pairwise compare-exchange: 0-1, 2-3, 4-5, 6-7
    cmp     %rbx, %rax
    jle     skip1
    xchg    %rax, %rbx
skip1:
    cmp     %r8, %rdx
    jle     skip2
    xchg    %rdx, %r8
skip2:
    cmp     %r10, %r9
    jle     skip3
    xchg    %r9, %r10
skip3:
    cmp     %r12, %r11
    jle     skip4
    xchg    %r11, %r12
skip4:

    # 0-2, 1-3, 4-6, 5-7
    cmp     %rdx, %rax
    jle     skip5
    xchg    %rax, %rdx
skip5:
    cmp     %r8, %rbx
    jle     skip6
    xchg    %rbx, %r8
skip6:
    cmp     %r11, %r9
    jle     skip7
    xchg    %r9, %r11
skip7:
    cmp     %r12, %r10
    jle     skip8
    xchg    %r10, %r12
skip8:

    # 1-2, 5-6
    cmp     %rdx, %rbx
    jle     skip9
    xchg    %rbx, %rdx
skip9:
    cmp     %r11, %r10
    jle     skip10
    xchg    %r10, %r11
skip10:

    # 0-4, 1-5, 2-6, 3-7
    cmp     %r9, %rax
    jle     skip11
    xchg    %rax, %r9
skip11:
    cmp     %r10, %rbx
    jle     skip12
    xchg    %rbx, %r10
skip12:
    cmp     %r11, %rdx
    jle     skip13
    xchg    %rdx, %r11
skip13:
    cmp     %r12, %r8
    jle     skip14
    xchg    %r8, %r12
skip14:

    # 1-4, 2-4, 3-5, 3-6
    cmp     %r9, %rbx
    jle     skip15
    xchg    %rbx, %r9
skip15:
    cmp     %r9, %rdx
    jle     skip16
    xchg    %rdx, %r9
skip16:
    cmp     %r10, %r8
    jle     skip17
    xchg    %r8, %r10
skip17:
    cmp     %r11, %r8
    jle     skip18
    xchg    %r8, %r11
skip18:

    # 2-5, 3-4
    cmp     %r10, %rdx
    jle     skip19
    xchg    %rdx, %r10
skip19:
    cmp     %r9, %r8
    jle     skip20
    xchg    %r8, %r9
skip20:

    # Store sorted values back
    mov     %rax, (%rsi, %rcx, 8)
    mov     %rbx, 8(%rsi, %rcx, 8)
    mov     %rdx, 16(%rsi, %rcx, 8)
    mov     %r8, 24(%rsi, %rcx, 8)
    mov     %r9, 32(%rsi, %rcx, 8)
    mov     %r10, 40(%rsi, %rcx, 8)
    mov     %r11, 48(%rsi, %rcx, 8)
    mov     %r12, 56(%rsi, %rcx, 8)

    add     $8, %rcx
    jmp     loop_start

done:
    ret
    .size sort8, .-sort8
