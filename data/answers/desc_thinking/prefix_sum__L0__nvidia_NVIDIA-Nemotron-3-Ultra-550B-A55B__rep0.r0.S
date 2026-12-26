.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # void prefix_sum(long n, const long *a, long *out)
    # RDI = n, RSI = a, RDX = out
    # Use RAX for running sum, RCX for loop counter

    xorq    %rax, %rax          # s = 0
    movq    %rdi, %rcx          # copy n to RCX
    shrq    $2, %rcx            # RCX = n / 4 (number of 4-element chunks)
    jz      .Lremainder         # if n < 4, skip main loop

    .p2align 4
.Lmain_loop:
    # Process 4 elements
    addq    (%rsi), %rax        # s += a[0]
    movq    %rax, (%rdx)        # out[0] = s
    addq    8(%rsi), %rax       # s += a[1]
    movq    %rax, 8(%rdx)       # out[1] = s
    addq    16(%rsi), %rax      # s += a[2]
    movq    %rax, 16(%rdx)      # out[2] = s
    addq    24(%rsi), %rax      # s += a[3]
    movq    %rax, 24(%rdx)      # out[3] = s

    addq    $32, %rsi           # a += 4
    addq    $32, %rdx           # out += 4
    decq    %rcx
    jnz     .Lmain_loop

.Lremainder:
    # Handle remaining 0-3 elements
    movq    %rdi, %rcx
    andq    $3, %rcx            # RCX = n % 4
    jz      .Lend

    .p2align 4
.Lrem_loop:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lrem_loop

.Lend:
    ret

.size prefix_sum, .-prefix_sum
