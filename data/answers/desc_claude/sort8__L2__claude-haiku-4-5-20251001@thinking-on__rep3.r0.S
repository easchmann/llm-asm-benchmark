.globl sort8
sort8:
    # rdi = n (number of elements)
    # rsi = pointer to array
    
    testq %rdi, %rdi
    jle .done
    
    xorq %r8, %r8               # r8 = group counter
    
.group_loop:
    movq %r8, %rax
    movq $8, %rcx
    imulq %rcx, %rax            # rax = 8 * r8
    cmpq %rdi, %rax
    jge .done                   # if 8*r8 >= n, exit
    
    imulq $8, %rax              # rax = 64 * r8 (byte offset)
    leaq (%rsi, %rax), %r9      # r9 = pointer to start of group
    
    xorq %r10, %r10             # r10 = pass counter
    
.pass_loop:
    cmpq $7, %r10
    jge .next_group
    
    xorq %r11, %r11             # r11 = comparison index
    
.compare_loop:
    movq $7, %rax
    subq %r10, %rax             # rax = 7 - pass counter
    cmpq %rax, %r11
    jge .next_pass              # if comparison index >= 7 - pass, next pass
    
    movq %r11, %rax
    shlq $3, %rax               # rax = r11 * 8 (multiply by 8)
    
    movq (%r9, %rax), %rcx      # rcx = element at index r11
    movq 8(%r9, %rax), %rdx     # rdx = element at index r11+1
    
    cmpq %rdx, %rcx             # compare rcx with rdx
    jle .no_swap                # if rcx <= rdx, skip swap
    
    # Swap elements
    movq %rdx, (%r9, %rax)      # store rdx at position r11
    movq %rcx, 8(%r9, %rax)     # store rcx at position r11+1
    
.no_swap:
    incq %r11
    jmp .compare_loop
    
.next_pass:
    incq %r10
    jmp .pass_loop
    
.next_group:
    incq %r8
    jmp .group_loop
    
.done:
    ret
