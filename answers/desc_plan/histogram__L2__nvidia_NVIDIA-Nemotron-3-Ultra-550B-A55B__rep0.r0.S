.global histogram
.text
histogram:
    # ------------------------------------------------------------
    # Zero the histogram array (hist) using AVX2 256-bit stores
    # ------------------------------------------------------------
    mov     rax, rdx            # rax = nbins (element counter)
    mov     r8, rcx             # r8  = running store pointer (hist)
    vxorpd  ymm0, ymm0, ymm0    # ymm0 = all-zero vector

.Lzero_vector:
    cmp     rax, 4
    jl      .Lzero_scalar
    vmovdqu [r8], ymm0          # store 4 zeros (32 bytes, unaligned safe)
    add     r8, 32
    sub     rax, 4
    jmp     .Lzero_vector

.Lzero_scalar:
    test    rax, rax
    jz      .Lmain_loop
    mov     qword ptr [r8], 0
    add     r8, 8
    dec     rax
    jnz     .Lzero_scalar

    # ------------------------------------------------------------
    # Main histogram loop: process data in chunks of 4 (AVX2)
    # ------------------------------------------------------------
.Lmain_loop:
    mov     rax, rdi            # rax = n (element counter)

.Lvector_loop:
    cmp     rax, 4
    jl      .Lscalar_loop
    vmovdqu ymm1, [rsi]         # load 4 x int64 from data (unaligned)
    vextracti128 xmm2, ymm1, 1  # xmm2 = high 128 bits (elements 2,3)

    # Extract four 64-bit indices from the two XMM registers
    vpextrq r8,  xmm1, 0        # element 0
    vpextrq r9,  xmm1, 1        # element 1
    vpextrq r10, xmm2, 0        # element 2
    vpextrq r11, xmm2, 1        # element 3

    # Increment corresponding histogram bins (RCX = hist base)
    inc     qword ptr [rcx + r8*8]
    inc     qword ptr [rcx + r9*8]
    inc     qword ptr [rcx + r10*8]
    inc     qword ptr [rcx + r11*8]

    add     rsi, 32             # advance data pointer by 4 elements
    sub     rax, 4
    jmp     .Lvector_loop

    # ------------------------------------------------------------
    # Scalar remainder loop (1-3 elements)
    # ------------------------------------------------------------
.Lscalar_loop:
    test    rax, rax
    jz      .Ldone
    mov     r8, [rsi]           # load single element
    inc     qword ptr [rcx + r8*8]
    add     rsi, 8
    dec     rax
    jnz     .Lscalar_loop

.Ldone:
    ret
