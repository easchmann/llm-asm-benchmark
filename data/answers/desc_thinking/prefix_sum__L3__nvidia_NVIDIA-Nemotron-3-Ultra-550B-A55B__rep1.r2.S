.section .text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # r8 = running sum (carry), rcx = vector loop count, r9 = scalar remainder
    xorq    %r8, %r8                # running sum = 0
    movq    %rdi, %rcx
    shrq    $2, %rcx                # rcx = n / 4 (number of 4-element chunks)
    movq    %rdi, %r9
    andq    $3, %r9                 # r9 = n % 4 (remaining elements)

    vpxor   %ymm3, %ymm3, %ymm3     # ymm3 = zero register

    testq   %rcx, %rcx
    jz      .Lscalar_loop           # if no full chunks, jump to scalar remainder

.Lvector_loop:
    vmovdqu (%rsi), %ymm0           # load 4 elements from a

    # Inclusive prefix sum within the 4 elements (ymm0 = [a0,a1,a2,a3])
    vpsrldq $8, %ymm0, %ymm1        # ymm1 = [0,a0, 0,a2] (shift right 8 bytes per 128-bit lane)
    vpaddq  %ymm1, %ymm0, %ymm0     # ymm0 = [a0, a0+a1, a2, a2+a3]

    # Broadcast the sum of first two elements (a0+a1) to high lane
    vextracti128 $0, %ymm0, %xmm1   # xmm1 = low 128 bits [a0, a0+a1]
    vshufpd $0x3, %xmm1, %xmm1, %xmm1  # xmm1 = [a0+a1, a0+a1] (broadcast second element)
    vinserti128 $1, %xmm1, %ymm3, %ymm2 # ymm2 = [0, 0, a0+a1, a0+a1] (insert into high lane, zero low)
    vpaddq  %ymm2, %ymm0, %ymm0     # ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # Add running sum (in r8) to all elements
    vmovq   %r8, %xmm4
    vpbroadcastq %xmm4, %ymm4
    vpaddq  %ymm4, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx)           # store 4 results to out

    # Update running sum to the last element of the chunk (which includes previous running sum)
    vextracti128 $1, %ymm0, %xmm1   # xmm1 = high 128 bits of ymm0 (elements 2,3)
    vpextrq $1, %xmm1, %r8          # r8 = high qword of xmm1 (element 3)

    addq    $32, %rsi               # advance a pointer by 4*8 = 32 bytes
    addq    $32, %rdx               # advance out pointer
    decq    %rcx
    jnz     .Lvector_loop

.Lscalar_loop:
    testq   %r9, %r9
    jz      .Ldone

    movq    (%rsi), %rax            # load next element
    addq    %rax, %r8               # running sum += element
    movq    %r8, (%rdx)             # store prefix sum
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r9
    jnz     .Lscalar_loop

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
