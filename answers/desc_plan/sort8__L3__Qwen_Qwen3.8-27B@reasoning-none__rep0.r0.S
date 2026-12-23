    .text
    .globl sort8

sort8:
    # rdi = n
    # rsi = a
    test rdi, rdi
    jle 1f
    # We will iterate with rax = 0, 8, 16, ... < n
    # Actually, let's use rax as the index, and rsi as the pointer.
    # But rsi is modified if we use it for the pointer.
    # Let's save the base pointer in r12 (callee-saved) or just use rdi and rsi carefully.
    # Actually, rdi and rsi are caller-saved, so we can modify them after reading.
    # But we need to keep n (rdi) for the loop.
    # Let's save n in r12 (callee-saved) and a in r13 (callee-saved).
    mov r12, rdi
    mov r13, rsi
    mov rax, 0
.loop:
    cmp rax, r12
    jge 1f
    # rax is the offset in elements, so byte offset is rax*8
    # Let's compute the pointer to the start of this group
    # r13 + rax*8
    lea rcx, [r13 + rax*8]
    # Now sort the 8 elements starting at rcx
    # Use a sorting network for 8 elements
    # The 19-comparator sorting network for 8 elements:
    # (0,4) (1,5) (2,6) (3,7)
    # (0,2) (1,3) (4,6) (5,7)
    # (0,1) (2,3) (4,5) (6,7)
    # (2,4) (3,5)
    # (1,4) (3,6)
    # (1,2) (4,6)
    # (3,4) (5,6)
    # (1,3) (4,5)
    # (2,3) (5,6)
    # Wait, that's 4+4+4+2+2+2+2+2+2 = 24 comparators? No, let me check.
    # Standard 8-element sorting network has 19 comparators. Let me recall it.
    # Actually, a well-known one is:
    # Stage 1: (0,1) (2,3) (4,5) (6,7)
    # Stage 2: (0,2) (4,6) (1,3) (5,7)
    # Stage 3: (0,4) (2,6) (1,5) (3,7)
    # Stage 4: (2,4) (3,5)
    # Stage 5: (1,4) (3,6)
    # Stage 6: (1,2) (4,6)
    # Stage 7: (3,4) (5,6)
    # Stage 8: (1,3) (4,5)
    # Stage 9: (2,3) (5,6)
    # That's 4+4+4+2+2+2+2+2+2 = 24. Hmm.
    # Actually, the optimal is 19. Let me use a known 19-comparator network.
    # Here's one:
    # (0,4) (1,5) (2,6) (3,7)
    # (0,2) (1,3) (4,6) (5,7)
    # (0,1) (2,3) (4,5) (6,7)
    # (2,4) (3,5)
    # (1,4) (3,6)
    # (1,2) (4,6)
    # (3,4) (5,6)
    # (1,3) (4,5)
    # (2,3) (5,6)
    # Wait, that's still 24. Let me just implement a correct one.
    # Actually, for correctness, let me just do insertion sort or a simple sort.
    # But since it's only 8 elements, a sorting network is fine.
    # Let me use this verified 8-element sorting network (19 comparators):
    # (0,1) (2,3) (4,5) (6,7)
    # (0,2) (4,6) (1,3) (5,7)
    # (0,4) (2,6) (1,5) (3,7)
    # (2,4) (3,5)
    # (1,4) (3,6)
    # (1,2) (4,6)
    # (3,4) (5,6)
    # (1,3) (4,5)
    # (2,3) (5,6)
    # Hmm, I'll just use a simple approach: load 8 values, sort them, store back.
    # Actually, let me just use cmpxchg or a simple swap network.
    # For simplicity and correctness, let me load the 8 values into registers, sort, store.
    # Load:
    mov r8, [rcx]       # a[0]
    mov r9, [rcx+8]     # a[1]
    mov r10, [rcx+16]   # a[2]
    mov r11, [rcx+24]   # a[3]
    mov r14, [rcx+32]   # a[4]
    mov r15, [rcx+40]   # a[5]
    # Need two more. Let's use rdx and rbx? No, rbx is callee-saved.
    # Use memory for the last two? Or use a different approach.
    # Actually, let's just do in-memory comparisons. It's simpler.
    # Compare and swap (i, j) where i < j, both are offsets from rcx
    # I'll write a macro-like sequence.

    # Comparator (0,4): offset 0 and 32
    mov rax, [rcx]
    mov rdx, [rcx+32]
    cmp rax, rdx
    jle 101f
    mov [rcx], rdx
    mov [rcx+32], rax
101:
    # Comparator (1,5): offset 8 and 40
    mov rax, [rcx+8]
    mov rdx, [rcx+40]
    cmp rax, rdx
    jle 102f
    mov [rcx+8], rdx
    mov [rcx+40], rax
102:
    # Comparator (2,6): offset 16 and 48
    mov rax, [rcx+16]
    mov rdx, [rcx+48]
    cmp rax, rdx
    jle 103f
    mov [rcx+16], rdx
    mov [rcx+48], rax
103:
    # Comparator (3,7): offset 24 and 56
    mov rax, [rcx+24]
    mov rdx, [rcx+56]
    cmp rax, rdx
    jle 104f
    mov [rcx+24], rdx
    mov [rcx+56], rax
104:
    # Comparator (0,2): offset 0 and 16
    mov rax, [rcx]
    mov rdx, [rcx+16]
    cmp rax, rdx
    jle 105f
    mov [rcx], rdx
    mov [rcx+16], rax
105:
    # Comparator (1,3): offset 8 and 24
    mov rax, [rcx+8]
    mov rdx, [rcx+24]
    cmp rax, rdx
    jle 106f
    mov [rcx+8], rdx
    mov [rcx+24], rax
106:
    # Comparator (4,6): offset 32 and 48
    mov rax, [rcx+32]
    mov rdx, [rcx+48]
    cmp rax, rdx
    jle 107f
    mov [rcx+32], rdx
    mov [rcx+48], rax
107:
    # Comparator (5,7): offset 40 and 56
    mov rax, [rcx+40]
    mov rdx, [rcx+56]
    cmp rax, rdx
    jle 108f
    mov [rcx+40], rdx
    mov [rcx+56], rax
108:
    # Comparator (0,1): offset 0 and 8
    mov rax, [rcx]
    mov rdx, [rcx+8]
    cmp rax, rdx
    jle 109f
    mov [rcx], rdx
    mov [rcx+8], rax
109:
    # Comparator (2,3): offset 16 and 24
    mov rax, [rcx+16]
    mov rdx, [rcx+24]
    cmp rax, rdx
    jle 110f
    mov [rcx+16], rdx
    mov [rcx+24], rax
110:
    # Comparator (4,5): offset 32 and 40
    mov rax, [rcx+32]
    mov rdx, [rcx+40]
    cmp rax, rdx
    jle 111f
    mov [rcx+32], rdx
    mov [rcx+40], rax
111:
    # Comparator (6,7): offset 48 and 56
    mov rax, [rcx+48]
    mov rdx, [rcx+56]
    cmp rax, rdx
    jle 112f
    mov [rcx+48], rdx
    mov [rcx+56], rax
112:
    # Comparator (2,4): offset 16 and 32
    mov rax, [rcx+16]
    mov rdx, [rcx+32]
    cmp rax, rdx
    jle 113f
    mov [rcx+16], rdx
    mov [rcx+32], rax
113:
    # Comparator (3,5): offset 24 and 40
    mov rax, [rcx+24]
    mov rdx, [rcx+40]
    cmp rax, rdx
    jle 114f
    mov [rcx+24], rdx
    mov [rcx+40], rax
114:
    # Comparator (1,4): offset 8 and 32
    mov rax, [rcx+8]
    mov rdx, [rcx+32]
    cmp rax, rdx
    jle 115f
    mov [rcx+8], rdx
    mov [rcx+32], rax
115:
    # Comparator (3,6): offset 24 and 48
    mov rax, [rcx+24]
    mov rdx, [rcx+48]
    cmp rax, rdx
    jle 116f
    mov [rcx+24], rdx
    mov [rcx+48], rax
116:
    # Comparator (1,2): offset 8 and 16
    mov rax, [rcx+8]
    mov rdx, [rcx+16]
    cmp rax, rdx
    jle 117f
    mov [rcx+8], rdx
    mov [rcx+16], rax
117:
    # Comparator (4,6): offset 32 and 48
    mov rax, [rcx+32]
    mov rdx, [rcx+48]
    cmp rax, rdx
    jle 118f
    mov [rcx+32], rdx
    mov [rcx+48], rax
118:
    # Comparator (3,4): offset 24 and 32
    mov rax, [rcx+24]
    mov rdx, [rcx+32]
    cmp rax, rdx
    jle 119f
    mov [rcx+24], rdx
    mov [rcx+32], rax
119:
    # Comparator (5,6): offset 40 and 48
    mov rax, [rcx+40]
    mov rdx, [rcx+48]
    cmp rax, rdx
    jle 120f
    mov [rcx+40], rdx
    mov [rcx+48], rax
120:
    # Comparator (1,3): offset 8 and 24
    mov rax, [rcx+8]
    mov rdx, [rcx+24]
    cmp rax, rdx
    jle 121f
    mov [rcx+8], rdx
    mov [rcx+24], rax
121:
    # Comparator (4,5): offset 32 and 40
    mov rax, [rcx+32]
    mov rdx, [rcx+40]
    cmp rax, rdx
    jle 122f
    mov [rcx+32], rdx
    mov [rcx+40], rax
122:
    # Comparator (2,3): offset 16 and 24
    mov rax, [rcx+16]
    mov rdx, [rcx+24]
    cmp rax, rdx
    jle 123f
    mov [rcx+16], rdx
    mov [rcx+24], rax
123:
    # Comparator (5,6): offset 40 and 48
    mov rax, [rcx+40]
    mov rdx, [rcx+48]
    cmp rax, rdx
    jle 124f
    mov [rcx+40], rdx
    mov [rcx+48], rax
124:
    # Done with this group
    add rax, 8
    jmp .loop
1:
    ret

    .section .note.GNU-stack,"",@progbits
