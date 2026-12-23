.text
.globl histogram
.type histogram, @function
.size histogram, .-histogram

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    pushq   %r12
    pushq   %r13

    # --- Phase 1: Zero hist[0..nbins-1] ---
    movq    %rcx, %r12        # r12 = write pointer for zeroing
    movq    %rdx, %r13        # r13 = nbins

    vxorps  %ymm0, %ymm0, %ymm0
    movq    %r13, %rax
    shrq    $2, %rax          # rax = nbins / 4  (number of 32-byte chunks)

.Lzero_loop:
    vmovdqu %ymm0, (%r12)
    addq    $32, %r12
    decq    %rax
    jnz     .Lzero_loop

    # Handle remaining 0–3 longs
    andq    $3, %r13          # r13 = nbins % 4
.Lzero_tail:
    movq    $0, (%r12)
    addq    $8, %r12
    decq    %r13
    jnz     .Lzero_tail

    # --- Phase 2: hist[data[i]]++ for i = 0..n-1 ---
    # rdi = n (decrementing counter)
    # rsi = running pointer into data
    # rcx = base of hist
.Lmain_loop:
    movq    (%rsi), %rax          # rax = data[i]  (bin index)
    movq    (%rcx,%rax,8), %rdx  # rdx = hist[data[i]]
    incq    %rdx
    movq    %rdx, (%rcx,%rax,8)  # store back

    addq    $8, %rsi
    decq    %rdi
    jnz     .Lmain_loop

    vzeroupper
    popq    %r13
    popq    %r12
    ret
