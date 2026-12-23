.section .text
.global sort8
.type sort8, @function
sort8:
    push %rbx
    mov %rdi, %rcx        # rcx = n (first argument)
    shr $3, %rcx          # rcx = n / 8
    test %rcx, %rcx
    jz .Lend
    mov %rsi, %rdi        # rdi = a (second argument, use as base pointer)
.Lloop:
    # Load 8 elements
    mov (%rdi), %rax
    mov 8(%rdi), %rbx
    mov 16(%rdi), %rdx
    mov 24(%rdi), %rsi
    mov 32(%rdi), %r8
    mov 40(%rdi), %r9
    mov 48(%rdi), %r10
    mov 56(%rdi), %r11

    # Sorting network (19 comparators)
    # (0,1)
    cmp %rax, %rbx
    jge 1f
    xchg %rax, %rbx
1:
    # (2,3)
    cmp %rdx, %rsi
    jge 2f
    xchg %rdx, %rsi
2:
    # (4,5)
    cmp %r8, %r9
    jge 3f
    xchg %r8, %r9
3:
    # (6,7)
    cmp %r10, %r11
    jge 4f
    xchg %r10, %r11
4:
    # (0,2)
    cmp %rax, %rdx
    jge 5f
    xchg %rax, %rdx
5:
    # (1,3)
    cmp %rbx, %rsi
    jge 6f
    xchg %rbx, %rsi
6:
    # (4,6)
    cmp %r8, %r10
    jge 7f
    xchg %r8, %r10
7:
    # (5,7)
    cmp %r9, %r11
    jge 8f
    xchg %r9, %r11
8:
    # (1,2)
    cmp %rbx, %rdx
    jge 9f
    xchg %rbx, %rdx
9:
    # (5,6)
    cmp %r9, %r10
    jge 10f
    xchg %r9, %r10
10:
    # (0,4)
    cmp %rax, %r8
    jge 11f
    xchg %rax, %r8
11:
    # (1,5)
    cmp %rbx, %r9
    jge 12f
    xchg %rbx, %r9
12:
    # (2,6)
    cmp %rdx, %r10
    jge 13f
    xchg %rdx, %r10
13:
    # (3,7)
    cmp %rsi, %r11
    jge 14f
    xchg %rsi, %r11
14:
    # (2,4)
    cmp %rdx, %r8
    jge 15f
    xchg %rdx, %r8
15:
    # (3,5)
    cmp %rsi, %r9
    jge 16f
    xchg %rsi, %r9
16:
    # (1,2)
    cmp %rbx, %rdx
    jge 17f
    xchg %rbx, %rdx
17:
    # (3,4)
    cmp %rsi, %r8
    jge 18f
    xchg %rsi, %r8
18:
    # (5,6)
    cmp %r9, %r10
    jge 19f
    xchg %r9, %r10
19:

    # Store back
    mov %rax, (%rdi)
    mov %rbx, 8(%rdi)
    mov %rdx, 16(%rdi)
    mov %rsi, 24(%rdi)
    mov %r8, 32(%rdi)
    mov %r9, 40(%rdi)
    mov %r10, 48(%rdi)
    mov %r11, 56(%rdi)

    add $64, %rdi
    dec %rcx
    jnz .Lloop

.Lend:
    pop %rbx
    ret
.size sort8, .-sort8
