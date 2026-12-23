    .text
    .globl sort8

sort8:
    # rdi = n (multiple of 8)
    # rsi = a (pointer to array of long)

    test rdi, rdi
    jle 1f

    mov r12, rdi      # save n (callee-saved, so we restore later... actually we don't need to restore since we're done)
    # Wait, r12 is callee-saved. We should save and restore if we use it.
    # But since we're writing a complete function, let's just use it and restore.
    # Actually, the plan said to avoid callee-saved. Let's use r11 or something?
    # But r11 is caller-saved. We need to keep n across the loop.
    # Let's use rdx to keep n? No, rdx is used in the sort.
    # Let's save n in r14 and rsi in r15?
    # r14 and r15 are callee-saved. We must save/restore them.
    # Alternatively, since the function is short, we can just push/pop r12, r13, r14, r15.
    # But let's try to avoid that.
    # We can keep n in rdx? No, rdx is used in the sort.
    # Let's just use r12 for n and r13 for a, and save/restore them.

    push r12
    push r13
    push r14
    push r15

    mov r12, rdi      # n
    mov r13, rsi      # a
    mov rax, 0        # index in elements

.loop:
    cmp rax, r12
    jge 2f

    # Compute base pointer for current group
    lea rcx, [r13 + rax*8]

    # Sorting network for 8 elements using comparators
    # Each comparator: if a[i] > a[j], swap

    # (0,4)
    mov rax, [rcx]
    mov rdx, [rcx+32]
    cmp rax, rdx
    jle 101f
    mov [rcx], rdx
    mov [rcx+32], rax
101:
    # (1,5)
    mov rax, [rcx+8]
    mov rdx, [rcx+40]
    cmp rax, rdx
    jle 102f
    mov [rcx+8], rdx
    mov [rcx+40], rax
102:
    # (2,6)
    mov rax, [rcx+16]
    mov rdx, [rcx+48]
    cmp rax, rdx
    jle 103f
    mov [rcx+16], rdx
    mov [rcx+48], rax
103:
    # (3,7)
    mov rax, [rcx+24]
    mov rdx, [rcx+56]
    cmp rax, rdx
    jle 104f
    mov [rcx+24], rdx
    mov [rcx+56], rax
104:
    # (0,2)
    mov rax, [rcx]
    mov rdx, [rcx+16]
    cmp rax, rdx
    jle 105f
    mov [rcx], rdx
    mov [rcx+16], rax
105:
    # (1,3)
    mov rax, [rcx+8]
    mov rdx, [rcx+24]
    cmp rax, rdx
    jle 106f
    mov [rcx+8], rdx
    mov [rcx+24], rax
106:
    # (4,6)
    mov rax, [rcx+32]
    mov rdx, [rcx+48]
    cmp rax, rdx
    jle 107f
    mov [rcx+32], rdx
    mov [rcx+48], rax
107:
    # (5,7)
    mov rax, [rcx+40]
    mov rdx, [rcx+56]
    cmp rax, rdx
    jle 108f
    mov [rcx+40], rdx
    mov [rcx+56], rax
108:
    # (0,1)
    mov rax, [rcx]
    mov rdx, [rcx+8]
    cmp rax, rdx
    jle 109f
    mov [rcx], rdx
    mov [rcx+8], rax
109:
    # (2,3)
    mov rax, [rcx+16]
    mov rdx, [rcx+24]
    cmp rax, rdx
    jle 110f
    mov [rcx+16], rdx
    mov [rcx+24], rax
110:
    # (4,5)
    mov rax, [rcx+32]
    mov rdx, [rcx+40]
    cmp rax, rdx
    jle 111f
    mov [rcx+32], rdx
    mov [rcx+40], rax
111:
    # (6,7)
    mov rax, [rcx+48]
    mov rdx, [rcx+56]
    cmp rax, rdx
    jle 112f
    mov [rcx+48], rdx
    mov [rcx+56], rax
112:
    # (2,4)
    mov rax, [rcx+16]
    mov rdx, [rcx+32]
    cmp rax, rdx
    jle 113f
    mov [rcx+16], rdx
    mov [rcx+32], rax
113:
    # (3,5)
    mov rax, [rcx+24]
    mov rdx, [rcx+40]
    cmp rax, rdx
    jle 114f
    mov [rcx+24], rdx
    mov [rcx+40], rax
114:
    # (1,4)
    mov rax, [rcx+8]
    mov rdx, [rcx+32]
    cmp rax, rdx
    jle 115f
    mov [rcx+8], rdx
    mov [rcx+32], rax
115:
    # (3,6)
    mov rax, [rcx+24]
    mov rdx, [rcx+48]
    cmp rax, rdx
    jle 116f
    mov [rcx+24], rdx
    mov [rcx+48], rax
116:
    # (1,2)
    mov rax, [rcx+8]
    mov rdx, [rcx+16]
    cmp rax, rdx
    jle 117f
    mov [rcx+8], rdx
    mov [rcx+16], rax
117:
    # (4,6)
    mov rax, [rcx+32]
    mov rdx, [rcx+48]
    cmp rax, rdx
    jle 118f
    mov [rcx+32], rdx
    mov [rcx+48], rax
118:
    # (3,4)
    mov rax, [rcx+24]
    mov rdx, [rcx+32]
    cmp rax, rdx
    jle 119f
    mov [rcx+24], rdx
    mov [rcx+32], rax
119:
    # (5,6)
    mov rax, [rcx+40]
    mov rdx, [rcx+48]
    cmp rax, rdx
    jle 120f
    mov [rcx+40], rdx
    mov [rcx+48], rax
120:
    # (1,3)
    mov rax, [rcx+8]
    mov rdx, [rcx+24]
    cmp rax, rdx
    jle 121f
    mov [rcx+8], rdx
    mov [rcx+24], rax
121:
    # (4,5)
    mov rax, [rcx+32]
    mov rdx, [rcx+40]
    cmp rax, rdx
    jle 122f
    mov [rcx+32], rdx
    mov [rcx+40], rax
122:
    # (2,3)
    mov rax, [rcx+16]
    mov rdx, [rcx+24]
    cmp rax, rdx
    jle 123f
    mov [rcx+16], rdx
    mov [rcx+24], rax
123:
    # (5,6)
    mov rax, [rcx+40]
    mov rdx, [rcx+48]
    cmp rax, rdx
    jle 124f
    mov [rcx+40], rdx
    mov [rcx+48], rax
124:
    # Advance to next group
    add rax, 8
    jmp .loop

2:
    pop r15
    pop r14
    pop r13
    pop r12
    ret

1:
    ret

    .section .note.GNU-stack,"",@progbits
