.globl popcount
.text

popcount:
    # Arguments:
    # %rdi = n (long)
    # %rsi = a (const unsigned long *)
    # %rdx = counts (long *)
    
    # Setup pointers and counter
    movq    %rdx, %r9       # r9 = counts (destination)
    movq    %rsi, %r8       # r8 = a (source)
    movq    %rdi, %rcx      # rcx = n (loop counter)
    
    # Load SWAR constants
    movabsq $0x5555555555555555, %rax
    movabsq $0x3333333333333333, %rbx
    movabsq $0x0F0F0F0F0F0F0F0F, %r11
    movabsq $0x0101010101010101, %r10
    
    testq   %rcx, %rcx
    jle     .done

.loop:
    movq    (%r8), %rsi
    
    # Step 1: Count bits in pairs
    movq    %rsi, %rdx
    shrq    $1, %rdx
    andq    %rax, %rdx
    subq    %rdx, %rsi
    
    # Step 2: Count bits in nibbles
    movq    %rsi, %rdx
    shrq    $2, %rdx
    andq    %rbx, %rdx
    andq    %rbx, %rsi
    addq    %rdx, %rsi
    
    # Step 3: Count bits in bytes
    movq    %rsi, %rdx
    shrq    $4, %rdx
    addq    %rdx, %rsi
    andq    %r11, %rsi
    
    # Step 4: Accumulate to high byte
    imulq   %r10, %rsi
    shrq    $56, %rsi
    
    movq    %rsi, (%r9)
    
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .loop

.done:
    ret
