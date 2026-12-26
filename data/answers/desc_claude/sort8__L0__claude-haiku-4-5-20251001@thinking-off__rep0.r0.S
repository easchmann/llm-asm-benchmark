.section .rodata
.align 16
NET:
    .byte 0, 1, 2, 3, 4, 5, 6, 7
    .byte 0, 2, 1, 3, 4, 6, 5, 7
    .byte 1, 2, 5, 6, 0, 4, 3, 7
    .byte 1, 5, 2, 6, 1, 4, 3, 6
    .byte 2, 4, 3, 5, 3, 4

.text
.globl sort8
.type sort8, @function

sort8:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    
    # rdi = n, rsi = a
    # r12 = a (pointer to array)
    # r13 = n (count)
    movq %rsi, %r12
    movq %rdi, %r13
    
    # Check if n <= 0
    cmpq $0, %r13
    jle .sort8_done
    
    xorq %r8, %r8        # g = 0 (group index)
    
.sort8_group_loop:
    cmpq %r13, %r8       # while g < n
    jge .sort8_done
    
    # v = a + g
    movq %r12, %rbx
    addq %r8, %rbx       # rbx now points to v = a + g
    
    # Process 19 comparisons for this group of 8
    xorq %rcx, %rcx      # c = 0
    
.sort8_compare_loop:
    cmpq $19, %rcx       # while c < 19
    jge .sort8_next_group
    
    # Load indices from NET array
    # NET is stored as bytes: 2 per comparison
    leaq NET(%rip), %rax
    movzbl (%rax, %rcx, 2), %r9d   # lo_idx = NET[c][0]
    movzbl 1(%rax, %rcx, 2), %r10d # hi_idx = NET[c][1]
    
    # Load values: lo = v[lo_idx], hi = v[hi_idx]
    movq (%rbx, %r9, 8), %r11      # lo = v[lo_idx]
    movq (%rbx, %r10, 8), %rax     # hi = v[hi_idx]
    
    # if (lo > hi) swap
    cmpq %rax, %r11
    jle .sort8_no_swap
    
    movq %rax, (%rbx, %r9, 8)      # v[lo_idx] = hi
    movq %r11, (%rbx, %r10, 8)     # v[hi_idx] = lo
    
.sort8_no_swap:
    incq %rcx             # c++
    jmp .sort8_compare_loop
    
.sort8_next_group:
    addq $8, %r8          # g += 8
    jmp .sort8_group_loop
    
.sort8_done:
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
