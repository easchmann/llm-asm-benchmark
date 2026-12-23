.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    xorq    %rax, %rax            # s = 0
    movq    %rdi, %rcx            # rcx = n
    testq   %rcx, %rcx
    jz      .Ldone                # n == 0 (though n >= 1 per spec)
    shrq    %rcx                  # rcx = n / 2
    jz      .Lsingle              # n == 1, handle last element

.Lloop_pair:
    vmovdqu (%rsi), %xmm0         # load 2 elements from a
    vmovdqa %xmm0, %xmm1
    vpslldq $8, %xmm1, %xmm1      # shift left 8 bytes: [0, a0]
    vpaddq  %xmm1, %xmm0, %xmm0   # inclusive scan: [a0, a0+a1]
    vmovq   %rax, %xmm2           # move accumulated sum s to xmm2
    vpunpcklqdq %xmm2, %xmm2, %xmm2  # duplicate s to both lanes
    vpaddq  %xmm2, %xmm0, %xmm0   # add s: [s+a0, s+a0+a1]
    vmovdqu %xmm0, (%rdx)         # store 2 results to out
    vpsrldq $8, %xmm0, %xmm1      # shift right 8 bytes to bring high element to low
    vmovq   %xmm1, %rax           # update s = last element (s + a0 + a1)
    addq    $16, %rsi             # advance a by 2 elements
    addq    $16, %rdx             # advance out by 2 elements
    decq    %rcx
    jnz     .Lloop_pair

    testq   $1, %rdi              # check if n is odd
    jz      .Ldone

.Lsingle:
    movq    (%rsi), %r8           # load last element
    addq    %r8, %rax             # s += last
    movq    %rax, (%rdx)          # store to out

.Ldone:
    ret
.size prefix_sum, .-prefix_sum
