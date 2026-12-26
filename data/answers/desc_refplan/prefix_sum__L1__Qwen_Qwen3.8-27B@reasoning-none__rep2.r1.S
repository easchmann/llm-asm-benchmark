    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # rcx = index i
    # rax = running sum

    xorq  %rax, %rax          # rax = 0
    xorq  %rcx, %rcx          # i = 0

.Lloop:
    # rax += a[i]  => rax += [rsi + 8*rcx]
    movq  (%rsi,%rcx,8), %r8
    addq  %r8, %rax

    # out[i] = rax
    movq  %rax, (%rdx,%rcx,8)

    incq  %rcx
    cmpq  %rdi, %rcx
    jl    .Lloop

    ret
    .size prefix_sum, .-prefix_sum
