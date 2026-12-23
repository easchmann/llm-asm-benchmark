.text
.globl prefix_sum
.type  prefix_sum, @function
.size  prefix_sum, .-prefix_sum

prefix_sum:
    # System V ABI: %rdi = n, %rsi = a, %rdx = out
    xorq   %rax, %rax              # running sum = 0
    movq   %rdi, %r8
    andq   $-2, %r8                # r8 = n & ~1 (largest even <= n)

    # Main loop: process 2 elements per iteration
1:
    movq   (%rsi), %r10            # r10 = a[i]
    addq   %r10, %rax              # rax = rs + a[i]
    movq   %rax, (%rdx)           # out[i] = rax
    movq   8(%rsi), %r10           # r10 = a[i+1]
    addq   %r10, %rax              # rax = rs + a[i] + a[i+1]
    movq   %rax, 8(%rdx)          # out[i+1] = rax
    addq   $16, %rsi               # advance a pointer
    addq   $16, %rdx               # advance out pointer
    subq   $2, %r8
    jnz    1b

    # Handle odd remainder (0 or 1 element)
    testq  $1, %rdi
    jz     2f
    movq   (%rsi), %r10
    addq   %r10, %rax
    movq   %rax, (%rdx)
2:
    ret
