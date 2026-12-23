.globl histogram
.text
histogram:
    # ------------------------------------------------------------
    # Zero the histogram array (hist) using AVX2 256-bit stores
    # ------------------------------------------------------------
    movq    %rdx, %rax            # rax = nbins (element counter)
    movq    %rcx, %r8             # r8  = running store pointer (hist)
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = all-zero vector

.Lzero_vector:
    cmpq    $4, %rax
    jl      .Lzero_scalar
    vmovdqu %ymm0, (%r8)          # store 4 zeros (32 bytes, unaligned safe)
    addq    $32, %r8
    subq    $4, %rax
    jmp     .Lzero_vector

.Lzero_scalar:
    testq   %rax, %rax
    jz      .Lmain_loop
    movq    $0, (%r8)
    addq    $8, %r8
    decq    %rax
    jnz     .Lzero_scalar

    # ------------------------------------------------------------
    # Main histogram loop: process data in chunks of 4 (AVX2)
    # ------------------------------------------------------------
.Lmain_loop:
    movq    %rdi, %rax            # rax = n (element counter)

.Lvector_loop:
    cmpq    $4, %rax
    jl      .Lscalar_loop
    vmovdqu (%rsi), %ymm1         # load 4 x int64 from data (unaligned)
    vextracti128 $1, %ymm1, %xmm2 # xmm2 = high 128 bits (elements 2,3)

    # Extract four 64-bit indices from the two XMM registers
    vpextrq $0, %xmm1, %r8        # element 0
    vpextrq $1, %xmm1, %r9        # element 1
    vpextrq $0, %xmm2, %r10       # element 2
    vpextrq $1, %xmm2, %r11       # element 3

    # Increment corresponding histogram bins (RCX = hist base)
    incq    (%rcx,%r8,8)
    incq    (%rcx,%r9,8)
    incq    (%rcx,%r10,8)
    incq    (%rcx,%r11,8)

    addq    $32, %rsi             # advance data pointer by 4 elements
    subq    $4, %rax
    jmp     .Lvector_loop

    # ------------------------------------------------------------
    # Scalar remainder loop (1-3 elements)
    # ------------------------------------------------------------
.Lscalar_loop:
    testq   %rax, %rax
    jz      .Ldone
    movq    (%rsi), %r8           # load single element
    incq    (%rcx,%r8,8)
    addq    $8, %rsi
    decq    %rax
    jnz     .Lscalar_loop

.Ldone:
    ret
