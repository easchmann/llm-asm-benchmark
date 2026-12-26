# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out

.globl prefix_sum
.type prefix_sum,@function

prefix_sum:
    xor     %rax, %rax          # s = 0
    xor     %rcx, %rcx          # i = 0
    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
