.globl sort8
.text
sort8:
    // rdi = n (number of elements)
    // rsi = a (pointer to array)
    
    test %rdi, %rdi
    jz .Ldone
    
    xor %r8, %r8                // r8 = g (group element offset, not byte offset)
    
.Louter_loop:
    cmp %r8, %rdi
    jge .Ldone
    
    // v = a + g*8 (a + g elements, each is 8 bytes)
    mov %rax, %rsi
    add %rax, %r8, lsl #3       // This won't work in AT&T, use different approach
    
    // Actually, compute v = a + g*8 properly
    mov %r10, %r8
    shl %r10, $3                // r10 = g * 8 (byte offset)
    lea %rax, (%rsi, %r10, 1)   // rax = a + g*8
    
    // Apply 19 comparators
    xor %r9, %r9                // r9 = comparator index
    
.Lcomparator_loop:
    cmp $19, %r9
    jge .Lnext_group
    
    // Load comparator indices from NET array
    lea %r10, NET(%rip)
    mov %r11b, (%r10, %r9, 2)   // NET[c][0]
    mov %r12b, 1(%r10, %r9, 2)  // NET[c][1]
    
    // Zero extend to 64-bit for indexing
    movzbl %r11b, %r11d
    movzbl %r12b, %r12d
    
    // Load array elements
    mov (%rax, %r11, 8), %r13   // lo = v[NET[c][0]]
    mov (%rax, %r12, 8), %r14   // hi = v[NET[c][1]]
    
    // Compare and conditionally swap
    cmp %r14, %r13
    jle .Lno_swap
    
    // Swap: if lo > hi, swap them
    mov %r14, (%rax, %r11, 8)
    mov %r13, (%rax, %r12, 8)
    
.Lno_swap:
    inc %r9
    jmp .Lcomparator_loop
    
.Lnext_group:
    add $8, %r8
    jmp .Louter_loop
    
.Ldone:
    ret

.data
.align 2
NET:
    .byte 0, 1, 2, 3, 4, 5, 6, 7
    .byte 0, 2, 1, 3, 4, 6, 5, 7
    .byte 1, 2, 5, 6, 0, 4, 3, 7
    .byte 1, 5, 2, 6, 1, 4, 3, 6
    .byte 2, 4, 3, 5, 3, 4
