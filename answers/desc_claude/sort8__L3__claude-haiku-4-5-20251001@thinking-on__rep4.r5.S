.globl sort8

sort8:
    /* rdi = n (number of elements) */
    /* rsi = a (pointer to array) */
    
    /* Save callee-saved registers */
    pushq %r12
    pushq %r13
    
    /* Calculate number of groups: n / 8 */
    movq %rdi, %rax
    shrq $3, %rax
    movq %rax, %r13        /* r13 = number of groups (preserved) */
    
    /* r8 = group counter */
    xorq %r8, %r8
    
.group_loop:
    cmpq %r8, %r13        /* Compare with number of groups in r13 */
    jle .done
    
    /* Calculate byte offset: r8 * 64 (8 elements * 8 bytes each) */
    movq %r8, %r9
    shlq $6, %r9
    
    /* r10 points to the start of the current group */
    leaq (%rsi, %r9), %r10
    
    /* Sort this group using insertion sort */
    movq $1, %r11
    
.inner_loop:
    cmpq $8, %r11
    jge .group_done
    
    /* Load a[i] */
    movq (%r10, %r11, 8), %rax
    
    /* j = i - 1 */
    movq %r11, %r12
    decq %r12
    
.shift_loop:
    cmpq $0, %r12
    jl .do_insert
    
    /* Load a[j] */
    movq (%r10, %r12, 8), %rdx
    
    /* if a[j] <= a[i], stop */
    cmpq %rax, %rdx
    jle .do_insert
    
    /* Move a[j] to a[j+1] */
    movq %rdx, 8(%r10, %r12, 8)
    
    decq %r12
    jmp .shift_loop
    
.do_insert:
    /* Insert a[i] at position j+1 */
    movq %rax, 8(%r10, %r12, 8)
    
    incq %r11
    jmp .inner_loop
    
.group_done:
    incq %r8
    jmp .group_loop
    
.done:
    /* Restore callee-saved registers */
    popq %r13
    popq %r12
    ret
