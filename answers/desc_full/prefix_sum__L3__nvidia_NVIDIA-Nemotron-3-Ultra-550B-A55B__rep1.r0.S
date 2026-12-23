.section .text
.global prefix_sum
.type prefix_sum, @function
prefix_sum:
    /* rdi = n (count), rsi = a (input), rdx = out (output) */
    /* Use xmm4 to hold the running carry broadcast to two 64-bit lanes */
    vpxor   %xmm4, %xmm4, %xmm4          # xmm4 = [0, 0] (initial carry)
    cmp     $4, %rdi
    jl      .L_remainder                 # if n < 4, handle with scalar code

.L_loop4:
    /* Load 4 elements (32 bytes) from input */
    vmovdqu (%rsi), %ymm0                # ymm0 = [a0, a1, a2, a3]

    /* Split into low and high 128-bit lanes */
    vmovdqa %xmm0, %xmm1                 # xmm1 = low lane  [a0, a1]
    vextracti128 $1, %ymm0, %xmm2        # xmm2 = high lane [a2, a3]

    /* Inclusive prefix sum on low lane (2 elements) */
    vpsrldq $8, %xmm1, %xmm3             # xmm3 = [0, a0]
    vpaddq  %xmm3, %xmm1, %xmm1          # xmm1 = [a0, a0+a1]

    /* Add carry from previous iteration */
    vpaddq  %xmm4, %xmm1, %xmm1          # xmm1 += carry

    /* New carry is the last element of low lane (sum up to a1) */
    vpermq  $0x15, %xmm1, %xmm4          # xmm4 = broadcast(xmm1[1])

    /* Inclusive prefix sum on high lane (2 elements) */
    vpsrldq $8, %xmm2, %xmm3             # xmm3 = [0, a2]
    vpaddq  %xmm3, %xmm2, %xmm2          # xmm2 = [a2, a2+a3]

    /* Add carry (sum up to a1) to high lane */
    vpaddq  %xmm4, %xmm2, %xmm2          # xmm2 = [a2+carry, a2+a3+carry]

    /* New carry is the last element of high lane (sum up to a3) */
    vpermq  $0x15, %xmm2, %xmm4          # xmm4 = broadcast(xmm2[1])

    /* Merge lanes back into ymm0 and store */
    vinserti128 $0, %xmm1, %ymm0, %ymm0  # low lane
    vinserti128 $1, %xmm2, %ymm0, %ymm0  # high lane
    vmovdqu %ymm0, (%rdx)                # store 4 results

    /* Advance pointers and loop */
    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rdi
    cmp     $4, %rdi
    jge     .L_loop4

.L_remainder:
    /* Handle remaining 0..3 elements */
    test    %rdi, %rdi
    jz      .L_done

    /* Move carry from xmm4 (low 64 bits) to scalar register */
    vmovq   %xmm4, %rax                  # rax = carry

.L_scalar_loop:
    mov     (%rsi), %rcx                 # load next element
    add     %rax, %rcx                   # add carry
    mov     %rcx, (%rdx)                 # store result
    mov     %rcx, %rax                   # update carry
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .L_scalar_loop

.L_done:
    vzeroupper                           # clean AVX state
    ret
