.text
.globl popcount
.type popcount, @function

popcount:
    # %rdi = n
    # %rsi = a
    # %rdx = counts

    # Move n to %rcx for loop control
    movq    %rdi, %rcx

    # Main vector loop: process 4 elements at a time
    # Check if n >= 4
    cmpq    $4, %rcx
    jb      .Ltail

.Lvector_loop:
    # Load 4 unsigned long (4 x 64-bit = 256 bits)
    vmovdqu %ymm0, (%rsi)

    # Count bits in each 64-bit lane
    vpopcntq %ymm0, %ymm1

    # Extract low 128 bits (elements 0 and 1)
    vextracti128 $0, %ymm1, %xmm1
    # Extract high 128 bits (elements 2 and 3)
    vextracti128 $1, %ymm1, %xmm2

    # Store element 0 (low 64 bits of %xmm1)
    vmovq   %rax, %xmm1
    movq    %rax, (%rdx)

    # Store element 1 (high 64 bits of %xmm1)
    # Swap the two 64-bit lanes in %xmm1
    # vpshufd with 0x11 swaps the two 32-bit halves, which also swaps the two 64-bit lanes
    vpshufd $0x11, %xmm1, %xmm1
    vmovq   %rax, %xmm1
    movq    %rax, 8(%rdx)

    # Store element 2 (low 64 bits of %xmm2)
    vmovq   %rax, %xmm2
    movq    %rax, 16(%rdx)

    # Store element 3 (high 64 bits of %xmm2)
    vpshufd $0x11, %xmm2, %xmm2
    vmovq   %rax, %xmm2
    movq    %rax, 24(%rdx)

    # Advance pointers
    addq    $32, %rsi
    addq    $32, %rdx

    # Decrement count by 4
    subq    $4, %rcx

    # Loop if more elements
    cmpq    $4, %rcx
    jge     .Lvector_loop

.Ltail:
    # Handle remaining 0, 1, 2, or 3 elements
    # Use scalar popcnt
.Ltail_loop:
    cmpq    $0, %rcx
    jle     .Ldone

    # Load one unsigned long
    movq    (%rsi), %rax

    # Count bits
    popcntq %rax, %rax

    # Store result
    movq    %rax, (%rdx)

    # Advance pointers
    addq    $8, %rsi
    addq    $8, %rdx

    # Decrement
    subq    $1, %rcx

    jmp     .Ltail_loop

.Ldone:
    ret

.size popcount, .-popcount
