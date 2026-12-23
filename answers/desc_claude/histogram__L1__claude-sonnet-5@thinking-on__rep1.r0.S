    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Arguments (System V AMD64):
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # ---- Zero the histogram array ----
    xor     eax, eax          # zero value
    mov     r8, rcx           # r8 = pointer walking through hist
    mov     r9, rdx           # r9 = remaining count of bins
    test    r9, r9
    jz      .Lskip_zero

.Lzero_loop:
    mov     [r8], rax
    add     r8, 8
    dec     r9
    jnz     .Lzero_loop

.Lskip_zero:
    # ---- Main histogram loop ----
    test    rdi, rdi
    jz      .Ldone

    xor     r10, r10          # loop index i

.Lmain_loop:
    mov     r11, [rsi + r10*8]      # r11 = data[i]
    incq    [rcx + r11*8]           # hist[data[i]]++
    inc     r10
    cmp     r10, rdi
    jl      .Lmain_loop

.Ldone:
    ret

    .size histogram, . - histogram
