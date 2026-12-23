.text
.globl histogram
.type histogram, @function
.align 16
histogram:
    .cfi_startproc
    # Save arguments in caller-saved registers
    mov     r8, rdi          # r8 = n
    mov     r9, rcx          # r9 = hist
    mov     r10, rsi         # r10 = data
    mov     r11, rdx         # r11 = nbins

    # Zero the histogram array (hist) using 32-byte AVX stores
    mov     rdi, r9          # rdi = hist pointer
    mov     rcx, r11         # rcx = nbins
    vxorpd  ymm0, ymm0, ymm0 # ymm0 = 0
    mov     rax, rcx
    shr     rax, 2           # rax = number of 32-byte chunks (4 longs per chunk)
    jz      .zero_remainder
.zero_loop:
    vmovdqu [rdi], ymm0      # store 4 zero longs
    add     rdi, 32
    dec     rax
    jnz     .zero_loop
.zero_remainder:
    and     rcx, 3           # rcx = remaining longs (0-3)
    jz      .hist_zeroed
.zero_scalar:
    mov     qword [rdi], 0
    add     rdi, 8
    dec     rcx
    jnz     .zero_scalar

.hist_zeroed:
    # Process the data array
    mov     rcx, r8          # rcx = n
    test    rcx, rcx
    jz      .done
    mov     rsi, r10         # rsi = data pointer
    mov     rdi, r9          # rdi = hist pointer

    # Main loop: process 4 elements per iteration
    mov     rax, rcx
    shr     rax, 2           # rax = number of 4-element chunks
    jz      .remainder_loop
    mov     rcx, rax         # rcx = chunk counter
.main_loop:
    mov     rax, [rsi]       # load 4 data elements
    mov     rdx, [rsi+8]
    mov     r10, [rsi+16]
    mov     r11, [rsi+24]
    inc     qword [rdi + rax*8]   # increment hist[data[i]]
    inc     qword [rdi + rdx*8]
    inc     qword [rdi + r10*8]
    inc     qword [rdi + r11*8]
    add     rsi, 32
    dec     rcx
    jnz     .main_loop

.remainder_loop:
    # Handle remaining 0-3 elements
    mov     rcx, r8
    and     rcx, 3           # rcx = n % 4
    jz      .done
.rem_loop:
    mov     rax, [rsi]
    inc     qword [rdi + rax*8]
    add     rsi, 8
    dec     rcx
    jnz     .rem_loop

.done:
    vzeroupper               # clean up AVX state
    ret
    .cfi_endproc
.size histogram, .-histogram
