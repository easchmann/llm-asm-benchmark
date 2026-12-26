ind.globl popcount
.text

popcount:
    # Arguments:
    # %rdi = n (long)
    # %rsi = a (const unsigned long *)
    # %rdx = counts (long *)
    
    # Prologue
    pushq   %rbx            # Save callee-saved register used for constant
    
    # Setup pointers and counter
    movq    %rdx, %r9       # r9 = counts (destination)
    movq    %rsi, %r8       # r8 = a (source)
    movq    %rdi, %rcx      # rcx = n (loop counter)
    
    # Load SWAR constants
    # x = x - ((x >> 1) & 0x5555555555555555)
    # x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    # x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    # x = (x * 0x0101010101010101) >> 56
    movabsq $0x5555555555555555, %rax
    movabsq $0x3333333333333333, %rbx
    movabsq $0x0F0F0F0F0F0F0F0F, %r11
    movabsq $0x0101010101010101, %r10
    
    # Check if n <= 0 (though problem says n >= 1)
    testq   %rcx, %rcx
    jle     .done

.loop:
    # Load a[i]
    movq    (%r8), %rsi
    
    # Step 1: Count bits in pairs
    movq    %rsi, %rdx
    shrq    $1, %rdx        # x >> 1
    andq    %rax, %rdx      # mask 0x55...
    subq    %rdx, %rsi      # x - ...
    
    # Step 2: Count bits in nibbles
    movq    %rsi, %rdx
    shrq    $2, %rdx        # x >> 2
    andq    %rbx, %rdx      # mask 0x33...
    andq    %rbx, %rsi
    addq    %rdx, %rsi
    
    # Step 3: Count bits in bytes
    movq    %rsi, %rdx
    shrq    $4, %rdx        # x >> 4
    addq    %rdx, %rsi
    andq    %r11, %rsi      # mask 0x0F...
    
    # Step 4: Accumulate to high byte
    imulq   %r10, %rsi      # multiply by 0x0101...
    shrq    $56, %rsi       # shift result to get byte sum
    
    # Store counts[i]
    movq    %rsi, (%r9)
    
    # Increment pointers and decrement counter
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .loop

.done:
    # Epilogue
    popq    %rbx
    ret
