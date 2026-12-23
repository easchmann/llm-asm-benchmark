# prefix_sum: out[i] = a[0] + ... + a[i]
#
# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out
#
# The running sum forms a serial dependency chain, so we implement it
# as a straightforward scalar loop that walks pointers through both
# arrays.  n is a runtime argument; the loop handles any n >= 1 (and
# even n == 0 gracefully, although the contract guarantees n >= 1).

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    # zero the running sum
    xor     %eax, %eax
    # clear loop counter
    xor     %ecx, %ecx
    # if n == 0, there is nothing to do (contract says n >= 1, but
    # we don't want to write anything for an empty array)
    test    %rdi, %rdi
    je      .Ldone

.Lloop:
    addq    (%rsi,%rcx,8), %rax     # s += a[i]
    movq    %rax, (%rdx,%rcx,8)     # out[i] = s
    inc     %rcx
    cmp     %rdi, %rcx
    jb      .Lloop

.Ldone:
    ret

    .size   prefix_sum, . - prefix_sum
