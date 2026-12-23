.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n (count)
    # rsi = a (input array)
    # rdx = out (output array)
    # rax = running sum (s)
    # rcx = loop counter

    xorq    %rax, %rax            # s = 0
    movq    %rdi, %rcx            # rcx = n
    shrq    $2, %rcx              # rcx = n / 4 (vector iterations)
    je      1f                    # if n < 4, skip vector loop

    .p2align 4
.Lvec_loop:
    vmovdqu (%rsi), %ymm0         # load 4 elements from a
    # Inclusive scan within the vector (4 lanes)
    vpalignr $8, %ymm0, %ymm0, %ymm1   # shift right by 1 qword: [0, a0, a1, a2]
    vpaddq   %ymm1, %ymm0, %ymm0        # [a0, a0+a1, a1+a2, a2+a3]
    vpalignr $16, %ymm0, %ymm0, %ymm1   # shift right by 2 qwords: [0, 0, a0, a0+a1]
    vpaddq   %ymm1, %ymm0, %ymm0        # [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    vpbroadcastq %rax, %ymm1      # broadcast running sum s to all lanes
    vpaddq   %ymm1, %ymm0, %ymm0  # add s to each prefix sum
    vmovdqu  %ymm0, (%rdx)        # store 4 results to out

    vextractq $3, %ymm0, %rax     # extract last lane (index 3) as new running sum s

    addq    $32, %rsi             # advance input pointer by 4*8 bytes
    addq    $32, %rdx             # advance output pointer by 4*8 bytes
    decq    %rcx
    jne     .Lvec_loop

1:  # Scalar remainder loop (n % 4 elements)
    movq    %rdi, %rcx
    andq    $3, %rcx              # rcx = n % 4
    je      2f

    .p2align 4
.Lscalar_loop:
    addq    (%rsi), %rax          # s += a[i]
    movq    %rax, (%rdx)          # out[i] = s
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jne     .Lscalar_loop

2:
    ret

.size prefix_sum, .-prefix_sum
