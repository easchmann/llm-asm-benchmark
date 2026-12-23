# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out

.globl prefix_sum
.type prefix_sum,@function

prefix_sum:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rax, %rax      # running sum
    xorq    %rcx, %rcx      # index

.Lloop:
    movq    (%rsi,%rcx,8), %r8
    addq    %r8, %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
