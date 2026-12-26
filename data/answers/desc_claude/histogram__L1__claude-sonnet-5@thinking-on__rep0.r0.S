    .text
    .globl histogram
    .type histogram,@function

histogram:
    # Arguments (System V AMD64):
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # --- Zero out hist[0..nbins-1] ---
    mov     %rcx, %r8        # r8 = running pointer into hist
    mov     %rdx, %r9        # r9 = remaining count (nbins)
.Lzero_loop:
    movq    $0, (%r8)
    addq    $8, %r8
    decq    %r9
    jnz     .Lzero_loop

    # --- Accumulate histogram ---
    xor     %r10, %r10       # r10 = loop index i
.Lmain_loop:
    cmpq    %rdi, %r10
    jge     .Lmain_done
    movq    (%rsi,%r10,8), %rax   # rax = data[i]
    incq    (%rcx,%rax,8)         # hist[data[i]] += 1
    incq    %r10
    jmp     .Lmain_loop
.Lmain_done:
    ret

    .size histogram, .-histogram
