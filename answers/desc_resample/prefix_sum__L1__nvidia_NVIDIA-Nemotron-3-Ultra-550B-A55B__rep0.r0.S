.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # void prefix_sum(long n, const long *a, long *out)
    # RDI = n, RSI = a, RDX = out
    xorq    %rax, %rax        # running sum = 0
    movq    %rdi, %rcx        # loop counter = n
    testq   %rcx, %rcx
    jz      .Ldone            # if n == 0 return (n >= 1 per spec, but safe)
.Lloop:
    addq    (%rsi), %rax      # rax += *a
    movq    %rax, (%rdx)      # *out = rax
    addq    $8, %rsi          # advance a
    addq    $8, %rdx          # advance out
    decq    %rcx
    jnz     .Lloop
.Ldone:
    ret
.size prefix_sum, .-prefix_sum
