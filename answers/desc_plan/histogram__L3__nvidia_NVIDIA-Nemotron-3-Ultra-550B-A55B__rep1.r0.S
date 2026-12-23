.text
.globl histogram
.type histogram, @function
histogram:
    # RDI = n, RSI = data, RDX = nbins, RCX = hist
    mov     r8, rdi           # r8 = n
    shr     r8, 2             # r8 = n_vec = n / 4
    mov     r9, rdi
    and     r9, 3             # r9 = remainder = n % 4

    test    r8, r8
    jz      remainder_loop    # skip vector loop if n_vec == 0

vector_loop:
    vmovdqu ymm0, [rsi]       # load 4 longs (32 bytes) from data
    add     rsi, 32           # advance data pointer by 32 bytes

    # Extract low 128 bits (lanes 0 and 1) from ymm0 -> xmm0 is already low half
    vpextrq rax, xmm0, 0      # lane 0
    inc     qword [rcx + rax*8]
    vpextrq rax, xmm0, 1      # lane 1
    inc     qword [rcx + rax*8]

    # Extract high 128 bits (lanes 2 and 3) into xmm1
    vextracti128 xmm1, ymm0, 1
    vpextrq rax, xmm1, 0      # lane 2
    inc     qword [rcx + rax*8]
    vpextrq rax, xmm1, 1      # lane 3
    inc     qword [rcx + rax*8]

    dec     r8
    jnz     vector_loop

remainder_loop:
    test    r9, r9
    jz      done
    mov     rax, [rsi]        # load single long
    inc     qword [rcx + rax*8]
    add     rsi, 8
    dec     r9
    jnz     remainder_loop

done:
    ret
.size histogram, .-histogram
