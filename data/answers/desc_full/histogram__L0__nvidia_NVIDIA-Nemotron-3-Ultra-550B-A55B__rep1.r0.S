.section .text
.globl histogram
.type histogram, @function
histogram:
    # Zero out hist array (nbins in rdx, hist in rcx)
    mov     r8, rdx            # r8 = nbins
    mov     r9, rcx            # r9 = hist
    vxorps  ymm0, ymm0, ymm0   # ymm0 = 0
    mov     r10, r8
    shr     r10, 2             # r10 = nbins / 4
    test    r10, r10
    jz      .zero_remainder
.zero_vector_loop:
    vmovdqu [r9], ymm0
    add     r9, 32
    dec     r10
    jnz     .zero_vector_loop
.zero_remainder:
    and     r8, 3              # r8 = nbins % 4
    jz      .zero_done
.zero_scalar_loop:
    mov     qword [r9], 0
    add     r9, 8
    dec     r8
    jnz     .zero_scalar_loop
.zero_done:

    # Histogram loop (n in rdi, data in rsi, hist in rcx)
    mov     r8, rdi            # r8 = n
    mov     r9, rsi            # r9 = data pointer
    mov     r10, rcx           # r10 = hist base
    mov     r11, r8
    shr     r11, 2             # r11 = n / 4
    test    r11, r11
    jz      .histo_remainder
.histo_loop4:
    mov     rax, [r9]
    mov     rcx, [r9+8]
    mov     rdx, [r9+16]
    mov     rsi, [r9+24]
    inc     qword [r10 + rax*8]
    inc     qword [r10 + rcx*8]
    inc     qword [r10 + rdx*8]
    inc     qword [r10 + rsi*8]
    add     r9, 32
    dec     r11
    jnz     .histo_loop4
.histo_remainder:
    and     r8, 3              # r8 = n % 4
    jz      .histo_done
.histo_scalar_loop:
    mov     rax, [r9]
    inc     qword [r10 + rax*8]
    add     r9, 8
    dec     r8
    jnz     .histo_scalar_loop
.histo_done:
    ret
.size histogram, .-histogram
