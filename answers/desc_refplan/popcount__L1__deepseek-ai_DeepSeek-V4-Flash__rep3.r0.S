.globl popcount
popcount:
    testq   %rdi, %rdi
    jle     .Ldone          # if n <= 0, return (though n >= 1 per spec)

    # Initialize constants in registers
    movabsq $0x5555555555555555, %r8   # mask for 2-bit groups
    movabsq $0x3333333333333333, %r9   # mask for 4-bit groups
    movabsq $0x0F0F0F0F0F0F0F0F, %r10  # mask for 8-bit groups
    movabsq $0x0101010101010101, %r11  # multiplier for summing bytes

.Lloop:
    movq    (%rsi), %rax               # load a[i]
    
    # Step 1: v = v - ((v >> 1) & 0x5555...)
    movq    %rax, %rcx                 # copy v
    shrq    $1, %rcx                   # v >> 1
    andq    %r8, %rcx                  # mask
    subq    %rcx, %rax                 # v = v - ((v >> 1) & mask)

    # Step 2: v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
    movq    %rax, %rcx                 # copy v
    andq    %r9, %rax                  # v & mask
    shrq    $2, %rcx                   # v >> 2
    andq    %r9, %rcx                  # mask
    addq    %rcx, %rax                 # v = (v & mask) + ((v >> 2) & mask)

    # Step 3: v = (v + (v >> 4)) & 0x0F0F...
    movq    %rax, %rcx                 # copy v
    shrq    $4, %rcx                   # v >> 4
    addq    %rcx, %rax                 # v = v + (v >> 4)
    andq    %r10, %rax                 # mask

    # Step 4: v = (v * 0x0101...) >> 56
    imulq   %r11, %rax                 # v = v * multiplier
    shrq    $56, %rax                  # v >> 56

    # Store result
    movq    %rax, (%rdx)               # counts[i] = result

    # Advance pointers and decrement counter
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop

.Ldone:
    ret
