    .globl popcount
    .text
    .type popcount, @function
popcount:
    # Arguments:
    # rdi: long n
    # rsi: const unsigned long *a
    # rdx: long *counts

    # Plan:
    # 1. Process 4 elements at a time using AVX2 if n >= 4.
    # 2. Handle the remaining elements (n % 4) with a scalar loop.
    
    movq    %rdi, %rcx          # Move n to rcx
    
    # Prepare AVX2 Constant for Byte Sum (4 64-bit zeros)
    vpxor   %ymm3, %ymm3, %ymm3 
    
    # Initialize loop counter to 0
    xorl    %r8d, %r8d          

.Lvector_loop:
    # Check if at least 4 elements remain
    movq    %rcx, %rax
    subq    %r8, %rax           # rax = n - i
    cmpq    $4, %rax
    jl      .Lscalar_start

    # Load 4 unsigned longs (256 bits) from a[i]
    vmovdqu (%rsi, %r8, 8), %ymm0

    # Count bits in YMM0
    # 1. Sums bytes within each 64-bit quadword
    vpsadbw %ymm3, %ymm0, %ymm1 
    # 2. Moves the accumulated sums from the high 128-bit lanes to the low 
    #    lanes of the corresponding 64-bit quads, effectively combining 
    #    the partial sums for each original 64-bit integer.
    vpermq  $0xd8, %ymm1, %ymm2 

    # Store results (counts[i] is long, so packed qwords)
    vmovdqu %ymm2, (%rdx, %r8, 8)

    # Advance pointers and counter
    addq    $4, %r8
    jmp     .Lvector_loop

.Lscalar_start:
    # Check if all elements are processed
    cmpq    %rcx, %r8
    jge     .Ldone

.Lscalar_loop:
    # Load a[i]
    movq    (%rsi, %r8, 8), %rax
    
    # C++: while (v) { v &= v - 1; c++; }
    # Implemented as a kernighan popcount loop
    xorl    %r9d, %r9d          # c = 0

.Linner_loop:
    testq   %rax, %rax
    jz      .Lstore_scalar      # if v == 0 break
    
    leaq    -1(%rax), %rcx      # t = v - 1
    andq    %rcx, %rax          # v = v & t (clears lowest set bit)
    
    incl    %r9d                # c++
    jmp     .Linner_loop

.Lstore_scalar:
    movslq  %r9d, %rcx          # Sign extend c (int) to long
    movq    %rcx, (%rdx, %r8, 8) # counts[i] = c

    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lscalar_loop

.Ldone:
    # Clean up AVX state
    vzeroupper
    ret
