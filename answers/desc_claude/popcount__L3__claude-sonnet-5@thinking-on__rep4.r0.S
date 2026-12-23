.globl popcount
.text
popcount:
    xorq    %rcx, %rcx          # index = 0
.Lloop:
    movq    (%rsi,%rcx,8), %rax # load a[i]
    popcnt  %rax, %rax          # count set bits
    movq    %rax, (%rdx,%rcx,8) # store counts[i]
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop
    ret
