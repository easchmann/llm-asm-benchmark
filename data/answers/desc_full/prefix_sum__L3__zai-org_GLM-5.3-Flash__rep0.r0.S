# void prefix_sum(long n, const long *a, long *out)
# System V AMD64 ABI: rdi = n, rsi = a, rdx = out
# Computes out[i] = sum_{j=0..i} a[j]

    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rcx = running index i
    xorl    %ecx, %ecx
    # rax = running sum, starts at 0
    xorq    %rax, %rax

.Lloop:
    # rax += a[i]
    addq    (%rsi,%rcx,8), %rax
    # out[i] = rax
    movq    %rax, (%rdx,%rcx,8)
    # i++
    incq    %rcx
    # loop while i < n (n >= 1 guaranteed, so at least one iteration runs)
    cmpq    %rdi, %rcx
    jne     .Lloop

    ret

    .size prefix_sum, .-prefix_sum
