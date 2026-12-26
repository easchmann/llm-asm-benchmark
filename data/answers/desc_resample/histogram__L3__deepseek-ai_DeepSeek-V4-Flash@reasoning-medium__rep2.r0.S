    .text
    .globl histogram
# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
    # Preserve arguments in caller-saved registers (r8-r11 are scratch)
    movq    %rdi, %r8          # r8 = n
    movq    %rsi, %r9          # r9 = data
    movq    %rdx, %r10         # r10 = nbins
    movq    %rcx, %r11         # r11 = hist

    # Zero out hist[0..nbins-1]
    movq    %r11, %rdi         # destination = hist
    movq    %r10, %rcx         # count = nbins
    xorl    %eax, %eax         # value = 0
    rep stosq                  # store 0 to each 8-byte slot

    # Main counting loop
    movq    %r9, %rsi          # pointer to data
    movq    %r8, %rcx          # loop counter = n
.Lloop:
    movq    (%rsi), %rax       # load data[i]
    incq    (%r11, %rax, 8)    # hist[data[i]]++
    addq    $8, %rsi           # advance to next element
    decq    %rcx
    jnz     .Lloop

    ret
