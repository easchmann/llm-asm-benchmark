    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    testq   %rdi, %rdi
    jle     .Ldone              # if n <= 0, return (not needed but safe)

    xorl    %eax, %eax          # running scalar sum = 0
    movq    %rdi, %rcx          # copy n
    andq    $7, %rcx            # remainder = n % 8
    je      .Lvector            # if n % 8 == 0, skip scalar part

.Lscalar_head:
    # scalar loop for the first (n % 8) elements
    xorl    %r8d, %r8d          # loop index
.Lscalar_loop:
    movq    (%rsi, %r8, 8), %r9
    addq    %r9, %rax
    movq    %rax, (%rdx, %r8, 8)
    incq    %r8
    cmpq    %rcx, %r8
    jl      .Lscalar_loop

    addq    %rcx, %rsi          # advance a pointer by scalar count
    addq    %rcx, %rdx          # advance out pointer by scalar count
    subq    %rcx, %rdi          # reduce n by scalar count
    jz      .Ldone              # if no more elements, done

.Lvector:
    # process 8 elements per iteration
    vpxor   %ymm0, %ymm0, %ymm0 # running vector sum = 0

.Lvector_loop:
    vmovdqu (%rsi), %ymm1       # load 8 longs from a
    vpaddq  %ymm1, %ymm0, %ymm0 # add to running sum (vector)
    vmovdqu %ymm0, (%rdx)       # store to out
    addq    $64, %rsi           # advance by 8 longs
    addq    $64, %rdx
    subq    $8, %rdi
    jnz     .Lvector_loop

    vextracti128 $1, %ymm0, %xmm1
    vpaddq  %xmm1, %xmm0, %xmm0 # combine high and low halves
    vmovdqa %xmm0, %xmm1
    vpsrlq  $32, %xmm1, %xmm1   # shift right by 4 bytes (for 64-bit halves)
    vpaddq  %xmm1, %xmm0, %xmm0 # combine 32-bit halves
    vmovq   %xmm0, %rax         # final running sum

.Ldone:
    ret
.size prefix_sum, .-prefix_sum
