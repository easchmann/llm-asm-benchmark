.globl prefix_sum
# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
prefix_sum:
    xorq %rax, %rax          # s = 0
    xorq %rcx, %rcx          # i = 0
.Lloop:
    movq (%rsi,%rcx,8), %r8  # load a[i]
    addq %r8, %rax           # s += a[i]
    movq %rax, (%rdx,%rcx,8) # out[i] = s
    incq %rcx
    cmpq %rdi, %rcx
    jl .Lloop
    ret
