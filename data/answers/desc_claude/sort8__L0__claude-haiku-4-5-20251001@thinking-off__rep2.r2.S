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
    
    // Compute v = a + g*8 (a + g elements, each is 8 bytes)
    mov %r8, %r10
    shl $3, %r10                // r10 = g * 8 (byte offset)
    lea (%rsi, %r10), %rax      // rax = a + g*8
    
    // Apply 19 comparators
    xor %r9, %r9                // r9 = comparator index
    
.Lcomparator_loop:
    cmp $19, %r9
    jge .Lnext_group
    
    // Load comparator indices from NET array
    lea NET(%rip), %r10
    mov (%r10, %r9, 2), %r11b   // Load both indices as byte pair
    
    // Extract individual indices
    movzbl %r11b, %r11d         // NET[c][0]
    mov %r11b, %r12b
    shr $8, %r12b
    movzbl %r12b, %r12d         // NET[c][1]
    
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
