.globl popcount
popcount:
    # rdi = n (number of elements)
    # rsi = a (pointer to unsigned long array)
    # rdx = counts (pointer to output long array)
    
    xor %rcx, %rcx              # i = 0
    
.Lloop:
    cmp %rcx, %rdi
    jge .Lend
    
    mov (%rsi, %rcx, 8), %rax   # load a[i]
    
    # Popcount using bit manipulation algorithm
    # Step 1: x -= (x >> 1) & 0x5555555555555555
    mov %rax, %r8
    shr $1, %r8
    movabs $0x5555555555555555, %r9
    and %r8, %r9
    sub %r9, %rax
    
    # Step 2: x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    movabs $0x3333333333333333, %r9
    mov %rax, %r8
    and %r9, %r8
    mov %rax, %r10
    shr $2, %r10
    and %r9, %r10
    add %r10, %r8
    mov %r8, %rax
    
    # Step 3: x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0f
    mov %rax, %r8
    shr $4, %r8
    add %r8, %rax
    movabs $0x0f0f0f0f0f0f0f0f, %r9
    and %r9, %rax
    
    # Step 4: x = (x * 0x0101010101010101) >> 56
    movabs $0x0101010101010101, %r8
    imul %r8, %rax
    shr $56, %rax
    
    mov %rax, (%rdx, %rcx, 8)   # counts[i] = result
    
    inc %rcx
    jmp .Lloop
    
.Lend:
    ret
