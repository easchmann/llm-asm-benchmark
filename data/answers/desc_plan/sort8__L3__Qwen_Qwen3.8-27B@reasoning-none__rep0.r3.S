    .text
    .globl sort8

sort8:
    # rdi = n (positive multiple of 8)
    # rsi = a (pointer to array of long)

    test rdi, rdi
    jle .done

    push r12
    push r13
    push r14
    push r15

    mov r12, rdi      # r12 = n (number of elements)
    mov r13, rsi      # r13 = a (base pointer)
    mov r14, 0        # r14 = element index within the array

.loop:
    cmp r14, r12
    jge .exit

    # Compute base pointer for current group: r15 = a + r14
    lea r15, [r13 + r14*8]

    # Sorting network for 8 elements using comparators
    # Each comparator: if a[i] > a[j], swap values at byte offsets i*8 and j*8

    # (0,4)
    mov rax, [r15]
    mov rcx, [r15+32]
    cmp rax, rcx
    jle 101f
    mov [r15], rcx
    mov [r15+32], rax
101:
    # (1,5)
    mov rax, [r15+8]
    mov rcx, [r15+40]
    cmp rax, rcx
    jle 102f
    mov [r15+8], rcx
    mov [r15+40], rax
102:
    # (2,6)
    mov rax, [r15+16]
    mov rcx, [r15+48]
    cmp rax, rcx
    jle 103f
    mov [r15+16], rcx
    mov [r15+48], rax
103:
    # (3,7)
    mov rax, [r15+24]
    mov rcx, [r15+56]
    cmp rax, rcx
    jle 104f
    mov [r15+24], rcx
    mov [r15+56], rax
104:
    # (0,2)
    mov rax, [r15]
    mov rcx, [r15+16]
    cmp rax, rcx
    jle 105f
    mov [r15], rcx
    mov [r15+16], rax
105:
    # (1,3)
    mov rax, [r15+8]
    mov rcx, [r15+24]
    cmp rax, rcx
    jle 106f
    mov [r15+8], rcx
    mov [r15+24], rax
106:
    # (4,6)
    mov rax, [r15+32]
    mov rcx, [r15+48]
    cmp rax, rcx
    jle 107f
    mov [r15+32], rcx
    mov [r15+48], rax
107:
    # (5,7)
    mov rax, [r15+40]
    mov rcx, [r15+56]
    cmp rax, rcx
    jle 108f
    mov [r15+40], rcx
    mov [r15+56], rax
108:
    # (0,1)
    mov rax, [r15]
    mov rcx, [r15+8]
    cmp rax, rcx
    jle 109f
    mov [r15], rcx
    mov [r15+8], rax
109:
    # (2,3)
    mov rax, [r15+16]
    mov rcx, [r15+24]
    cmp rax, rcx
    jle 110f
    mov [r15+16], rcx
    mov [r15+24], rax
110:
    # (4,5)
    mov rax, [r15+32]
    mov rcx, [r15+40]
    cmp rax, rcx
    jle 111f
    mov [r15+32], rcx
    mov [r15+40], rax
111:
    # (6,7)
    mov rax, [r15+48]
    mov rcx, [r15+56]
    cmp rax, rcx
    jle 112f
    mov [r15+48], rcx
    mov [r15+56], rax
112:
    # (2,4)
    mov rax, [r15+16]
    mov rcx, [r15+32]
    cmp rax, rcx
    jle 113f
    mov [r15+16], rcx
    mov [r15+32], rax
113:
    # (3,5)
    mov rax, [r15+24]
    mov rcx, [r15+40]
    cmp rax, rcx
    jle 114f
    mov [r15+24], rcx
    mov [r15+40], rax
114:
    # (1,4)
    mov rax, [r15+8]
    mov rcx, [r15+32]
    cmp rax, rcx
    jle 115f
    mov [r15+8], rcx
    mov [r15+32], rax
115:
    # (3,6)
    mov rax, [r15+24]
    mov rcx, [r15+48]
    cmp rax, rcx
    jle 116f
    mov [r15+24], rcx
    mov [r15+48], rax
116:
    # (1,2)
    mov rax, [r15+8]
    mov rcx, [r15+16]
    cmp rax, rcx
    jle 117f
    mov [r15+8], rcx
    mov [r15+16], rax
117:
    # (4,6)
    mov rax, [r15+32]
    mov rcx, [r15+48]
    cmp rax, rcx
    jle 118f
    mov [r15+32], rcx
    mov [r15+48], rax
118:
    # (3,4)
    mov rax, [r15+24]
    mov rcx, [r15+32]
    cmp rax, rcx
    jle 119f
    mov [r15+24], rcx
    mov [r15+32], rax
119:
    # (5,6)
    mov rax, [r15+40]
    mov rcx, [r15+48]
    cmp rax, rcx
    jle 120f
    mov [r15+40], rcx
    mov [r15+48], rax
120:
    # (1,3)
    mov rax, [r15+8]
    mov rcx, [r15+24]
    cmp rax, rcx
    jle 121f
    mov [r15+8], rcx
    mov [r15+24], rax
121:
    # (4,5)
    mov rax, [r15+32]
    mov rcx, [r15+40]
    cmp rax, rcx
    jle 122f
    mov [r15+32], rcx
    mov [r15+40], rax
122:
    # (2,3)
    mov rax, [r15+16]
    mov rcx, [r15+24]
    cmp rax, rcx
    jle 123f
    mov [r15+16], rcx
    mov [r15+24], rax
123:
    # (5,6)
    mov rax, [r15+40]
    mov rcx, [r15+48]
    cmp rax, rcx
    jle 124f
    mov [r15+40], rcx
    mov [r15+48], rax
124:
    # Advance to next group: 8 elements = 8 * 8 bytes = 64 bytes, so 8 in element index
    add r14, 8
    jmp .loop

.exit:
    pop r15
    pop r14
    pop r13
    pop r12

.done:
    ret

    .section .note.GNU-stack,"",@progbits
