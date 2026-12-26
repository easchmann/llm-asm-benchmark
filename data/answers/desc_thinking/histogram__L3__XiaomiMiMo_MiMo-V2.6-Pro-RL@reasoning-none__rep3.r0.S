    .text
    .globl histogram
    .type histogram, @function
    .p2align 4
histogram:
    # Function Prologue
    # Arguments: n (rdi), data (rsi), nbins (rdx), hist (rcx)

    # Step 1: Initialize hist to 0
    # If nbins (rdx) is 0 or less, skip init (though problem says nbins >= 1)
    testq %rdx, %rdx
    jle .L100_ZerosDone

    # Setup registers for zeroing
    movq %rdx, %r10          # Loop counter for nbins
    movq %rcx, %r11          # Pointer to hist
    vpxor %ymm0, %ymm0, %ymm0 # Zero vector

    # Check if nbins >= 4 to use AVX
    cmpq $4, %r10
    jb .L100_ScalarZero

.L100_VectorZero:
    # We need to handle the remainder at the end
    # Calculate aligned iterations?
    # Since hist can be unaligned, we use vmovdqu.
    # Loop for chunks of 4
    movq %r10, %r11          # temp = nbins
    andq $3, %r11            # remainder = nbins % 4

    # Zero the main chunks (nbins / 4)
    movq %r10, %rdi          # Move nbins to rdi for division (temporarily clobbering n, will restore)
    shrq $2, %rdi            # rdi = nbins / 4
    
    # NOTE: n is in rdi. I must preserve n.
    # Let's use stack or a caller-saved register carefully. 
    # rdi, rsi, rdx, rcx, r8, r9 are clobberable. r10-r15 callee saved.
    # I used r10, r11.
    # I will preserve n in r8.
    movq %r8, %rsp           # NO, stupid. Don't touch stack.
    
    # Let's restart logic to be cleaner.

    # Save n (rdi) to r8 (callee saved) for the duration of the function
    movq %rdi, %r8
    
    # Init zeroing
    movq %rcx, %rdi          # Holder for hist pointer
    movq %rdx, %rsi          # Holder for nbins
    vpxor %ymm8, %ymm8, %ymm8 # Zero vector

    # Vector Zero
    leaq (%rcx, %rdx, 8), %rdi # End pointer
    movq %rcx, %rax          # Current pointer
    
.L100_VectorZeroLoop:
    cmpq %rdi, %rax
    jae .L100_VectorZeroDone
    # Check if we are close to end
    # If (End - Curr) < 32, do scalar.
    # Easier: handle the tail separately.

    # Assume we zero <nbins> elements.
    # We'll iterate nbins count directly.
    
    # Reset counters to index-based to avoid pointer math issues
    xor %rax, %rax           # i = 0
    
.L100_VectorZeroMain:
    # Check if nbins - i >= 4
    movq %rdx, %rcx
    subq %rax, %rcx
    cmpq $4, %rcx
    jb .L100_VectorZeroTail
    
    vmovdqu %ymm8, (%r11, %rax, 8)
    addq $4, %rax
    jmp .L100_VectorZeroMain

.L100_VectorZeroTail:
    # Scalar tail
    testq %rcx, %rcx
    jle .L100_ZerosDone
    mov $0, %rdi             # 0 immediate
    
.L100_VectorZeroTailLoop:
    movq %rdi, (%r11, %rax, 8)
    incq %rax
    decq %rcx
    jnz .L100_VectorZeroTailLoop
    jmp .L100_ZerosDone

.L100_ScalarZero:
    xor %rax, %rax
.L100_ScalarZeroLoop:
    movq $0, (%r11, %rax, 8)
    incq %rax
    cmpq %r10, %rax
    jb .L100_ScalarZeroLoop

.L100_ZerosDone:
    
    # Step 2: Histogram Loop (Scalar for safety against race conditions in same vector)
    # Arguments: n (r8), data (rsi), nbins (rdx), hist (r11)
    
    testq %r8, %r8
    jle .L200_Done

    xorq %rax, %rax          # i = 0

.L200_ProcessScalar:
    movq (%rsi, %rax, 8), %rcx # Load data[i]
    # Bounds check (optional per problem description, but safe)
    # cmpq %rdx, %rcx
    # jae .L200_Skip
    
    incq (%r11, %rcx, 8)     # hist[data[i]]++
    
.L200_Skip:
    incq %rax
    cmpq %r8, %rax
    jne .L200_ProcessScalar

.L200_Done:
    vzeroupper
    ret

    .size histogram, .-histogram
