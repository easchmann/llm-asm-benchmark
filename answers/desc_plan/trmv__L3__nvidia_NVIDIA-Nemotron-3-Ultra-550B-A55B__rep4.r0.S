.text
.globl trmv
.type trmv, @function
trmv:
    # Save arguments to non-volatile registers
    mov     r8, rdi          # r8 = n
    mov     r9, rsi          # r9 = L
    mov     r10, rdx         # r10 = x
    mov     r11, rcx         # r11 = y

    # Initialize outer loop index i = 0
    xor     rdi, rdi         # rdi = i

.Louter:
    # Loop condition: if i >= n, exit
    cmp     rdi, r8
    jge     .Lend

    # Compute row start offset in bytes: i * n * 8
    mov     rax, rdi
    imul    rax, r8          # rax = i * n
    shl     rax, 3           # rax = i * n * 8

    # Number of full 4-element vectors in this row: (i+1) >> 2
    mov     rcx, rdi
    inc     rcx              # rcx = i + 1
    shr     rcx, 2           # rcx = (i+1) / 4

    # Column byte offset within the row
    xor     rsi, rsi         # rsi = 0

    # Zero vector accumulator
    vxorpd  ymm0, ymm0, ymm0

    # Vectorized loop over 4-element chunks
    test    rcx, rcx
    jz      .Lvec_done
.Lvec_loop:
    vmovupd ymm1, [r9 + rax + rsi]   # Load 4 doubles from L
    vmovupd ymm2, [r10 + rsi]        # Load 4 doubles from x
    vmulpd  ymm3, ymm1, ymm2         # Multiply
    vaddpd  ymm0, ymm0, ymm3         # Accumulate
    add     rsi, 32                  # Advance by 4*8 bytes
    dec     rcx
    jnz     .Lvec_loop
.Lvec_done:

    # Horizontal sum of ymm0 -> xmm0 (low 64 bits hold total)
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm0, xmm0, xmm1
    vhaddpd xmm0, xmm0, xmm0

    # Remainder elements: (i+1) & 3
    mov     rdx, rdi
    inc     rdx
    and     rdx, 3

    test    rdx, rdx
    jz      .Lrem_done
.Lrem_loop:
    vmovsd  xmm1, [r9 + rax + rsi]   # Load L element
    vmovsd  xmm2, [r10 + rsi]        # Load x element
    vmulsd  xmm1, xmm1, xmm2         # Multiply
    vaddsd  xmm0, xmm0, xmm1         # Accumulate
    add     rsi, 8
    dec     rdx
    jnz     .Lrem_loop
.Lrem_done:

    # Store result y[i]
    vmovsd  [r11 + rdi*8], xmm0

    # Next row
    inc     rdi
    jmp     .Louter

.Lend:
    ret

.size trmv, .-trmv
