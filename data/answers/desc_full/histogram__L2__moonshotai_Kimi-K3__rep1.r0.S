    .text
    .globl  histogram
    .type   histogram, @function
histogram:
    movq    %rcx, %r9          # r9 = hist
    movq    %rdi, %r8          # r8 = n
    movq    %r9, %rdi          # rdi = destination for stosq
    movq    %rdx, %rcx         # rcx = nbins
    xorq    %rax, %rax         # fill value = 0
    rep stosq                  # hist[0 .. nbins-1] = 0

    testq   %r8, %r8
    je      .Ldone
.Lloop:
    movq    (%rsi), %rax       # rax = data[i]
    incq    (%r9,%rax,8)       # hist[data[i]]++
    addq    $8, %rsi
    decq    %r8
    jne     .Lloop
.Ldone:
    ret
    .size   histogram, .-histogram
