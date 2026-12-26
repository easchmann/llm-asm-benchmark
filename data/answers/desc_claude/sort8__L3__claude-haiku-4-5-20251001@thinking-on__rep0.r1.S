.globl sort8

sort8:
    # rdi = n (number of elements, multiple of 8)
    # rsi = a (pointer to array of long)
    
    testq %rdi, %rdi
    jle .done
    
    xorq %r8, %r8          # group index (in elements)
    
.next_group:
    cmpq %rdi, %r8         # if group index >= n, done
    jge .done
    
    leaq (%rsi, %r8, 8), %r9  # address of current group
    
    # Bubble sort the 8 elements in this group
    xorq %r10, %r10        # pass counter (0 to 6)
    
.next_pass:
    cmpq $7, %r10
    jge .group_done
    
    xorq %r11, %r11        # element index (0 to ...)
    movq $7, %rcx
    subq %r10, %rcx        # number of comparisons in this pass
    
.next_compare:
    cmpq %rcx, %r11
    jge .next_pass_inc
    
    # Compare elements at offset and offset+8
    movq (%r9, %r11, 8), %rax
    movq 8(%r9, %r11, 8), %rbx
    cmpq %rbx, %rax
    jle .no_swap
    
    # Swap if out of order
    movq %rbx, (%r9, %r11, 8)
    movq %rax, 8(%r9, %r11, 8)
    
.no_swap:
    incq %r11
    jmp .next_compare
    
.next_pass_inc:
    incq %r10
    jmp .next_pass
    
.group_done:
    addq $8, %r8           # move to next group
    jmp .next_group
    
.done:
    ret
