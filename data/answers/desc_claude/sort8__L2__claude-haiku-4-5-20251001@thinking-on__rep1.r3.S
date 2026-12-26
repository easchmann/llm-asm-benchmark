.globl sort8

sort8:
    # %rdi = n (number of elements)
    # %rsi = a (pointer to array)
    
    push %rbx              # Save rbx (callee-saved register)
    
    # Calculate number of groups: n / 8
    mov %rdi, %rax
    shr $3, %rax
    
    xor %rcx, %rcx         # group index
    
.group_loop:
    cmp %rax, %rcx
    jge .done
    
    # Calculate address of current group: rsi + rcx*64
    mov %rcx, %rdx
    sal $6, %rdx
    add %rsi, %rdx
    
    # Selection sort of 8 elements at rdx
    xor %r8, %r8           # i = 0 (outer loop index)
    
.outer_loop:
    cmp $7, %r8
    jge .group_done
    
    mov %r8, %r9           # min_index = i
    mov %r8, %r10
    inc %r10               # j = i + 1 (inner loop index)
    
.inner_loop:
    cmp $8, %r10
    jge .inner_done
    
    # Load values for comparison
    mov (%rdx, %r9, 8), %rax   # rax = elements[min_index]
    mov (%rdx, %r10, 8), %rbx  # rbx = elements[j]
    
    # If elements[j] >= elements[min_index], skip update
    cmp %rax, %rbx
    jge .no_update
    
    mov %r10, %r9          # min_index = j
    
.no_update:
    inc %r10
    jmp .inner_loop
    
.inner_done:
    # Swap elements[i] and elements[min_index] if i != min_index
    cmp %r9, %r8
    je .no_swap_needed
    
    mov (%rdx, %r8, 8), %rax   # rax = elements[i]
    mov (%rdx, %r9, 8), %rbx   # rbx = elements[min_index]
    mov %rbx, (%rdx, %r8, 8)   # elements[i] = rbx
    mov %rax, (%rdx, %r9, 8)   # elements[min_index] = rax
    
.no_swap_needed:
    inc %r8
    jmp .outer_loop
    
.group_done:
    inc %rcx
    jmp .group_loop
    
.done:
    pop %rbx               # Restore rbx
    ret
