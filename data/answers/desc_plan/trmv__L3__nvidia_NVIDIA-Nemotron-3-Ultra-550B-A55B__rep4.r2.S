.code64
.text
.globl trmv
.type trmv, @function
trmv:
    # Save arguments to caller-saved registers
    mov     %rdi, %r8          # r8 = n
    mov     %rsi, %r9          # r9 = L
    mov     %rdx, %r10         # r10 = x
    mov     %rcx, %r11         # r11 = y

    # Initialize outer loop index i = 0
    xor     %rdi, %rdi         # rdi = i

.Louter:
    # Loop condition: if i >= n, exit
    cmp     %rdi, %r8
    jge     .Lend

    # Compute row start offset in bytes: i * n * 8
    mov     %rdi, %rax
    imul    %r8, %rax          # rax = i * n
    shl     $3, %rax           # rax = i * n * 8

    # Number of full 4-element vectors in this row: (i+1) >> 2
    mov     %rdi, %rcx
    inc     %rcx               # rcx = i + 1
    shr     $2, %rcx           # rcx = (i+1) / 4

    # Column byte offset within the row
    xor     %rsi, %rsi         # rsi = 0

    # Zero vector accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # Vectorized loop over 4-element chunks
    test    %rcx, %rcx
    jz      .Lvec_done
.Lvec_loop:
    mov     %rax, %rdx
    add     %rsi, %rdx         # rdx = row_offset + col_offset
    vmovupd (%r9, %rdx), %ymm1   # Load 4 doubles from L
    vmovupd (%r10, %rsi), %ymm2  # Load 4 doubles from x
    vmulpd  %ymm1, %ymm2, %ymm3  # Multiply
    vaddpd  %ymm3, %ymm0, %ymm0  # Accumulate
    add     $32, %rsi            # Advance by 4*8 bytes
    dec     %rcx
    jnz     .Lvec_loop
.Lvec_done:

    # Horizontal sum of ymm0 -> xmm0 (low 64 bits hold total)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Remainder elements: (i+1) & 3
    mov     %rdi, %rcx
    inc     %rcx
    and     $3, %rcx

    test    %rcx, %rcx
    jz      .Lrem_done
.Lrem_loop:
    mov     %rax, %rdx
    add     %rsi, %rdx         # rdx = row_offset + col_offset
    vmovsd  (%r9, %rdx), %xmm1   # Load L element
    vmovsd  (%r10, %rsi), %xmm2  # Load x element
    vmulsd  %xmm1, %xmm2, %xmm1  # Multiply
    vaddsd  %xmm1, %xmm0, %xmm0  # Accumulate
    add     $8, %rsi
    dec     %rcx
    jnz     .Lrem_loop
.Lrem_done:

    # Store result y[i]
    vmovsd  %xmm0, (%r11, %rdi, 8)

    # Next row
    inc     %rdi
    jmp     .Louter

.Lend:
    vzeroupper
    ret

.size trmv, .-trmv
