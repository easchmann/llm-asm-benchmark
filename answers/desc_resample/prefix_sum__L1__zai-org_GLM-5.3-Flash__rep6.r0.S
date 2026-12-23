    .text
# void prefix_sum(long n, const long *a, long *out)
# Args: n    in %rdi
#       a    in %rsi
#       out  in %rdx
# Runs: s = 0; result = running sum

    .globl prefix_sum
    .type  prefix_sum, @function
prefix_sum:
    # Accumulator in %rax, starts at 0
    xorl    %eax, %eax

.Lloop:
    # s = s + a[i]
    addq    (%rsi), %rax
    # out[i] = s
    movq    %rax, (%rdx)

    # Advance pointers to the next element
    addq    $8, %rsi
    addq    $8, %rdx

    # Loop counter
    decl    %edi
    jne     .Lloop

    ret
    .size  prefix_sum, . - prefix_sum
