    .text
    .globl sort8
    .type sort8, @function

sort8:
    # rdi = n, rsi = a
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    xor %ecx, %ecx               # i = 0

.Lloop:
    cmp %rdi, %rcx
    jge .Ldone

    # Load 8 longs into registers
    mov (%rsi, %rcx, 8), %rax
    mov 8(%rsi, %rcx, 8), %rbx
    mov 16(%rsi, %rcx, 8), %rdx
    mov 24(%rsi, %rcx, 8), %r8
    mov 32(%rsi, %rcx, 8), %r9
    mov 40(%rsi, %rcx, 8), %r10
    mov 48(%rsi, %rcx, 8), %r11
    mov 56(%rsi, %rcx, 8), %r12

    # Sorting network (19 compares)
    # Use compare-and-swap with branches

    # (0,1)
    cmp %rbx, %rax
    jle .L01done
    xchg %rax, %rbx
.L01done:
    # (2,3)
    cmp %r8, %rdx
    jle .L23done
    xchg %rdx, %r8
.L23done:
    # (4,5)
    cmp %r10, %r9
    jle .L45done
    xchg %r9, %r10
.L45done:
    # (6,7)
    cmp %r12, %r11
    jle .L67done
    xchg %r11, %r12
.L67done:
    # (0,2)
    cmp %rdx, %rax
    jle .L02done
    xchg %rax, %rdx
.L02done:
    # (1,3)
    cmp %r8, %rbx
    jle .L13done
    xchg %rbx, %r8
.L13done:
    # (4,6)
    cmp %r11, %r9
    jle .L46done
    xchg %r9, %r11
.L46done:
    # (5,7)
    cmp %r12, %r10
    jle .L57done
    xchg %r10, %r12
.L57done:
    # (0,4)
    cmp %r9, %rax
    jle .L04done
    xchg %rax, %r9
.L04done:
    # (1,5)
    cmp %r10, %rbx
    jle .L15done
    xchg %rbx, %r10
.L15done:
    # (2,6)
    cmp %r11, %rdx
    jle .L26done
    xchg %rdx, %r11
.L26done:
    # (3,7)
    cmp %r12, %r8
    jle .L37done
    xchg %r8, %r12
.L37done:
    # (1,2)
    cmp %rdx, %rbx
    jle .L12done
    xchg %rbx, %rdx
.L12done:
    # (5,6)
    cmp %r11, %r10
    jle .L56done
    xchg %r10, %r11
.L56done:
    # (0,1) again
    cmp %rbx, %rax
    jle .L01bdone
    xchg %rax, %rbx
.L01bdone:
    # (2,3) again
    cmp %r8, %rdx
    jle .L23bdone
    xchg %rdx, %r8
.L23bdone:
    # (4,5) again
    cmp %r10, %r9
    jle .L45bdone
    xchg %r9, %r10
.L45bdone:
    # (6,7) again
    cmp %r12, %r11
    jle .L67bdone
    xchg %r11, %r12
.L67bdone:
    # (3,4)
    cmp %r9, %r8
    jle .L34done
    xchg %r8, %r9
.L34done:

    # Store back
    mov %rax, (%rsi, %rcx, 8)
    mov %rbx, 8(%rsi, %rcx, 8)
    mov %rdx, 16(%rsi, %rcx, 8)
    mov %r8, 24(%rsi, %rcx, 8)
    mov %r9, 32(%rsi, %rcx, 8)
    mov %r10, 40(%rsi, %rcx, 8)
    mov %r11, 48(%rsi, %rcx, 8)
    mov %r12, 56(%rsi, %rcx, 8)

    add $8, %rcx
    jmp .Lloop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size sort8, .-sort8
