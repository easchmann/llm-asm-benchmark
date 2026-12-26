.text
.globl histogram
.type histogram, @function
histogram:
    # RDI = n, RSI = data, RDX = nbins, RCX = hist
    movq    %rdi, %r8           # r8 = n
    shrq    $2, %r8             # r8 = n_vec = n / 4
    movq    %rdi, %r9
    andq    $3, %r9             # r9 = remainder = n % 4

    testq   %r8, %r8
    jz      remainder_loop      # skip vector loop if n_vec == 0

vector_loop:
    vmovdqu (%rsi), %ymm0       # load 4 longs (32 bytes) from data
    addq    $32, %rsi           # advance data pointer by 32 bytes

    # Extract low 128 bits (lanes 0 and 1) from ymm0 -> xmm0 is already low half
    vpextrq $0, %xmm0, %rax     # lane 0
    incq    (%rcx,%rax,8)
    vpextrq $1, %xmm0, %rax     # lane 1
    incq    (%rcx,%rax,8)

    # Extract high 128 bits (lanes 2 and 3) into xmm1
    vextracti128 $1, %ymm0, %xmm1
    vpextrq $0, %xmm1, %rax     # lane 2
    incq    (%rcx,%rax,8)
    vpextrq $1, %xmm1, %rax     # lane 3
    incq    (%rcx,%rax,8)

    decq    %r8
    jnz     vector_loop

remainder_loop:
    testq   %r9, %r9
    jz      done
    movq    (%rsi), %rax        # load single long
    incq    (%rcx,%rax,8)
    addq    $8, %rsi
    decq    %r9
    jnz     remainder_loop

done:
    ret
.size histogram, .-histogram
