.globl sort8
.text
sort8:
    // rdi = n (number of elements)
    // rsi = a (pointer to array)
    
    test %rdi, %rdi
    jz .Ldone
    
    xor %r8, %r8                // r8 = g (group byte offset)
    
.Louter_loop:
    cmp %r8, %rdi
    jle .Ldone
    
    // v = a + g
    lea %rax, [%rsi + %r8*8]
    
    // Apply 19 comparators
    xor %r9, %r9                // r9 = comparator index
    
.Lcomparator_loop:
    cmp $19, %r9
    jge .Lnext_group
    
    // Load comparator indices
    lea %r10, [rip + NET]
    movzx %r11, byte [%r10 + %r9*2]      // NET[c][0]
    movzx %r12, byte [%r10 + %r9*2 + 1]  // NET[c][1]
    
    // Load array elements
    mov %r13, [%rax + %r11*8]   // lo = v[NET[c][0]]
    mov %r14, [%rax + %r12*8]   // hi = v[NET[c][1]]
    
    // Compare and conditionally swap
    cmp %r13, %r14
    jle .Lno_swap
    
    // Swap: if lo > hi, swap them
    mov [%rax + %r11*8], %r14
    mov [%rax + %r12*8], %r13
    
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
