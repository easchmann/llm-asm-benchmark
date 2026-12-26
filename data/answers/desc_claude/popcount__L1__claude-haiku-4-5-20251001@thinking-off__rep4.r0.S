.globl popcount
.type popcount, @function
popcount:
    /* Arguments:
       rdi = n (number of elements)
       rsi = a (pointer to unsigned long array)
       rdx = counts (pointer to long array for output)
    */
    
    /* Handle n <= 0 */
    cmp $0, %rdi
    jle .Ldone
    
    /* Initialize loop counter */
    xor %rcx, %rcx        /* rcx = i = 0 */
    
.Lloop:
    cmp %rcx, %rdi        /* compare i with n */
    jle .Ldone
    
    /* Load a[i] from memory */
    mov (%rsi, %rcx, 8), %rax    /* rax = a[i] */
    
    /* Count the number of 1-bits in rax using popcnt instruction */
    popcnt %rax, %rax            /* rax = popcount(a[i]) */
    
    /* Store result in counts[i] */
    mov %rax, (%rdx, %rcx, 8)    /* counts[i] = rax */
    
    /* Increment loop counter */
    inc %rcx
    jmp .Lloop
    
.Ldone:
    ret
