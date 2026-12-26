.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # RDI = n, RSI = a, RDX = out
    xorq    %rax, %rax            # running sum s = 0
    movq    %rdi, %rcx            # rcx = n
    shrq    $1, %rcx              # rcx = n / 2 (number of 2-element chunks)
    testq   %rcx, %rcx
    jz      .Lremainder           # if n < 2, skip vector loop

.Lloop:
    vmovdqu (%rsi), %xmm0         # load 2 elements from a
    vmovq   %rax, %xmm1           # broadcast running sum to low 64 bits of xmm1
    vpaddq  %xmm0, %xmm1, %xmm0   # add running sum to first element
    vmovdqa %xmm0, %xmm2          # copy for scan
    vpsrldq $8, %xmm2, %xmm2      # shift right by 8 bytes -> [0, xmm0[0]]
    vpaddq  %xmm0, %xmm2, %xmm0   # inclusive scan: xmm0 = [s+a0, s+a0+a1]
    vmovdqu %xmm0, (%rdx)         # store 2 results to out
    vpextrq $1, %xmm0, %rax       # extract new running sum (high 64 bits)
    addq    $16, %rsi             # advance a pointer
    addq    $16, %rdx             # advance out pointer
    decq    %rcx
    jnz     .Lloop

.Lremainder:
    testq   $1, %rdi              # check if n is odd
    jz      .Ldone
    addq    (%rsi), %rax          # process last element: s += a[last]
    movq    %rax, (%rdx)          # store final prefix sum

.Ldone:
    ret
