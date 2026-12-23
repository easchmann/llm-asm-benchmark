.text
.globl histogram
.type histogram, @function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # --- Zero hist[0..nbins-1] ---
    movq    %rdx, %r8
.Lzero:
    decq    %r8
    movq    $0, (%rcx,%r8,8)
    jnz     .Lzero

    # --- Main loop: hist[data[i]]++ ---
.Lmain:
    movq    (%rsi), %rax
    lock incq (%rcx,%rax,8)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lmain

    ret
