        .text
        .globl  histogram
        .type   histogram, @function
histogram:
        # Arguments (System V AMD64 ABI):
        #   rdi = n
        #   rsi = data
        #   rdx = nbins
        #   rcx = hist

        # --- Zero out hist[0 .. nbins-1] ---
        xor     %rax, %rax
.zero_loop:
        cmp     %rax, %rdx          # computes rdx - rax
        jle     .zero_done          # exit when rax >= nbins
        movq    $0, (%rcx,%rax,8)
        inc     %rax
        jmp     .zero_loop
.zero_done:

        # --- Count occurrences ---
        xor     %rax, %rax
.main_loop:
        cmp     %rax, %rdi          # computes rdi - rax
        jle     .main_done          # exit when rax >= n
        mov     (%rsi,%rax,8), %r8  # r8 = data[i]
        incq    (%rcx,%r8,8)        # hist[r8]++
        inc     %rax
        jmp     .main_loop
.main_done:
        ret

        .size   histogram, .-histogram
