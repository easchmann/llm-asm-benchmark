.globl sort8

sort8:
    # %rdi = n (number of elements)
    # %rsi = a (pointer to array)
    
    # Calculate number of groups: n / 8
    mov %rdi, %rax
    shr $3, %rax
    
    xor %ecx, %ecx         # group index
    
.group_loop:
    cmp %eax, %ecx
    jge .done
    
    # Calculate address of current group: rsi + rcx*64
    mov %rcx, %rdx
    sal $6, %rdx
    add %rsi, %rdx
    
    # Selection sort of 8 elements at rdx
    xor %r8d, %r8d         # i = 0 (outer loop index)
    
.outer_loop:
    cmp $7, %r8d
    jge .group_done
    
    mov %r8d, %r9d         # min_index = i
    mov %r8d, %r10d
    inc %r10d              # j = i + 1 (inner loop index)
    
.inner_loop:
    cmp $8, %r10d
    jge .inner_done
    
    # Load values for comparison
    mov (%rdx, %r9d, 8), %rax   # rax = elements[min_index]
    mov (%rdx, %r10d, 8), %rbx  # rbx = elements[j]
    
    # If elements[j] >= elements[min_index], skip update
    cmp %rax, %rbx
    jge .no_update
    
    mov %r10d, %r9d        # min_index = j
    
.no_update:
    inc %r10d
    jmp .inner_loop
    
.inner_done:
    # Swap elements[i] and elements[min_index] if i != min_index
    cmp %r9d, %r8d
    je .no_swap_needed
    
    mov (%rdx, %r8d, 8), %rax   # rax = elements[i]
    mov (%rdx, %r9d, 8), %rbx   # rbx = elements[min_index]
    mov %rbx, (%rdx, %r8d, 8)   # elements[i] = rbx
    mov %rax, (%rdx, %r9d, 8)   # elements[min_index] = rax
    
.no_swap_needed:
    inc %r8d
    jmp .outer_loop
    
.group_done:
    inc %ecx
    jmp .group_loop
    
.done:
    ret
