.text
.globl histogram
.type histogram, @function
histogram:
    # ------------------------------------------------------------
    # Zero-initialize hist[0 .. nbins-1]
    # ------------------------------------------------------------
    # RCX = hist (base), RDX = nbins
    mov     %rcx, %r10            # r10 = temporary pointer for zeroing
    mov     %rdx, %r11            # r11 = nbins
    shr     $2, %r11              # r11 = nbins / 4 (number of 4-element chunks)
    vxorps  %ymm1, %ymm1, %ymm1   # ymm1 = 0
    test    %r11, %r11
    jz      zero_remainder
zero_loop:
    vmovdqu %ymm1, (%r10)         # store 4 zeros (32 bytes)
    add     $32, %r10
    dec     %r11
    jnz     zero_loop

zero_remainder:
    mov     %rdx, %r11
    and     $3, %r11              # r11 = nbins % 4
    test    %r11, %r11
    jz      counting_setup
    xor     %rax, %rax            # rax = 0
zero_rem_loop:
    mov     %rax, (%r10)          # store single zero
    add     $8, %r10
    dec     %r11
    jnz     zero_rem_loop

# ------------------------------------------------------------
# Counting loops
# ------------------------------------------------------------
counting_setup:
    # RDI = n, RSI = data, RCX = hist (original base, unchanged)
    mov     %rdi, %r8             # r8 = n
    shr     $2, %r8               # r8 = n_vec = n / 4
    mov     %rdi, %r9
    and     $3, %r9               # r9 = remainder = n % 4

    test    %r8, %r8
    jz      remainder_loop        # skip vector loop if n_vec == 0

vector_loop:
    vmovdqu (%rsi), %ymm0         # load 4 longs (32 bytes) from data
    add     $32, %rsi             # advance data pointer

    # Low 128 bits (lanes 0,1) are in xmm0
    vpextrq $0, %xmm0, %rax       # lane 0
    incq    (%rcx,%rax,8)
    vpextrq $1, %xmm0, %rax       # lane 1
    incq    (%rcx,%rax,8)

    # High 128 bits (lanes 2,3) -> xmm1
    vextracti128 $1, %ymm0, %xmm1
    vpextrq $0, %xmm1, %rax       # lane 2
    incq    (%rcx,%rax,8)
    vpextrq $1, %xmm1, %rax       # lane 3
    incq    (%rcx,%rax,8)

    dec     %r8
    jnz     vector_loop

remainder_loop:
    test    %r9, %r9
    jz      done
    mov     (%rsi), %rax          # load single long
    incq    (%rcx,%rax,8)
    add     $8, %rsi
    dec     %r9
    jnz     remainder_loop

done:
    ret
.size histogram, .-histogram
