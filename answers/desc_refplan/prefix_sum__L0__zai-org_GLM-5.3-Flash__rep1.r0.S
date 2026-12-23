# void prefix_sum(long n, const long *a, long *out)
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
#
# Computes the inclusive prefix sum: out[i] = a[0] + a[1] + ... + a[i].

    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    # rdI: n, rsi: a, rdx: out
    xorl    %eax, %eax          # rax = running sum s = 0
    xorl    %ecx, %ecx          # rcx = index i = 0
    jmp     .Lcheck             # handle n==1 (and any n) up front
.Lloop:
    addq    (%rsi,%rcx,8), %rax # s += a[i]
    movq    %rax, (%rdx,%rcx,8) # out[i] = s
    incq    %rcx                # i++
.Lcheck:
    cmpq    %rdi, %rcx
    jl      .Lloop              # i < n
    ret
    .size prefix_sum, .-prefix_sum
