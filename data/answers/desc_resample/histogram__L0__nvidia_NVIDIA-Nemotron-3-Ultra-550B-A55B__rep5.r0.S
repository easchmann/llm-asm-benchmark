.text
.globl histogram
.type histogram, @function

histogram:
    # Zero the histogram array (hist) using AVX2 256-bit stores (4 longs per store)
    # Arguments: RDI = n, RSI = data, RDX = nbins, RCX = hist
    mov     r8, rdx             # r8 = nbins
    xor     r9, r9              # r9 = byte offset = 0
    vxorps  ymm0, ymm0, ymm0    # ymm0 = 0
    shr     r8, 2               # r8 = number of 256-bit vectors (nbins/4)
    jz      .zero_remainder
.zero_loop:
    vmovupd [rcx + r9], ymm0    # store 4 zeros
    add     r9, 32              # advance by 32 bytes (4*8)
    dec     r8
    jnz     .zero_loop
.zero_remainder:
    and     rdx, 3              # rdx = nbins % 4
    jz      .histogram
    mov     r8, rdx             # remainder count
.zero_rem_loop:
    mov     QWORD PTR [rcx + r9], 0
    add     r9, 8
    dec     r8
    jnz     .zero_rem_loop

.histogram:
    # Main histogram loop: process 4 elements per iteration
    mov     r8, rdi             # r8 = n
    shr     r8, 2               # r8 = n/4
    jz      .hist_remainder
.hist_loop4:
    mov     rax, [rsi]          # data[0]
    mov     r9,  [rsi + 8]      # data[1]
    mov     r10, [rsi + 16]     # data[2]
    mov     r11, [rsi + 24]     # data[3]
    add     rsi, 32             # advance data pointer by 4 elements
    inc     QWORD PTR [rcx + rax*8]
    inc     QWORD PTR [rcx + r9*8]
    inc     QWORD PTR [rcx + r10*8]
    inc     QWORD PTR [rcx + r11*8]
    dec     r8
    jnz     .hist_loop4

.hist_remainder:
    and     rdi, 3              # rdi = n % 4
    jz      .done
.hist_rem_loop:
    mov     rax, [rsi]
    inc     QWORD PTR [rcx + rax*8]
    add     rsi, 8
    dec     rdi
    jnz     .hist_rem_loop

.done:
    vzeroupper                  # clean up AVX state
    ret

.size histogram, .-histogram
