    .text
    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Clear hist array: nbins * 8 bytes of zeros
    # We need to zero out nbins elements.
    # Save rcx (hist pointer) since rep stosq clobbers rcx (count) and rdi (destination).
    # Actually, rep stosq uses rdi as destination and rcx as count.
    # We need to be careful: rdi is n, so we can't use it directly.
    # Let's save registers or use different approach.
    
    # Let's use a simple loop to zero hist, since sizes are runtime.
    # Zero hist[0..nbins-1]
    testq   %rdx, %rdx
    jle     .Lzero_done   # nbins is at least 1 per spec, but be safe

    movq    $0, %rax
.Lzero_loop:
    movq    $0, (%rcx, %rax, 8)
    incq    %rax
    cmpq    %rdx, %rax
    jl      .Lzero_loop
.Lzero_done:

    # Now iterate over data
    testq   %rdi, %rdi
    jle     .Ldone

    xorl    %eax, %eax
.Lloop:
    # load data[rax]
    movq    (%rsi, %rax, 8), %r8

    # increment hist[r8]
    lock incl (%rcx, %r8, 8)

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop

.Ldone:
    ret

    .size histogram, .-histogram
