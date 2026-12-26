# void prefix_sum(long n, const long *a, long *out)
# Computes out[i] = a[0] + a[1] + ... + a[i]
#
# System V AMD64 calling convention:
#   rdi = n (number of elements, >= 1)
#   rsi = a (input array)
#   rdx = out (output array, does not overlap a)

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    # rax = running sum, initialized to 0
    xorq    %rax, %rax
    # rcx = element index, initialized to 0
    xorq    %rcx, %rcx

.Lloop:
    # running += a[i]
    addq    (%rsi,%rcx,8), %rax
    # out[i] = running
    movq    %rax, (%rdx,%rcx,8)
    # ++i
    incq    %rcx
    # loop while i < n
    cmpq    %rdi, %rcx
    jb      .Lloop

    ret

    .size   prefix_sum, . - prefix_sum
