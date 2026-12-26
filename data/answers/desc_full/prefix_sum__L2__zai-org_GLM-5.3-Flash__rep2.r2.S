# void prefix_sum(long n, const long *a, long *out)
# out[i] = a[0] + a[1] + ... + a[i]
#
# System V AMD64: rdi = n, rsi = a, rdx = out
# Uses AVX2 (integer vector ops), no AVX-512, no calls.

    .text
    .globl prefix_sum
    .p2align 4
prefix_sum:
    # ymm2 = broadcast carry (running total of all previously processed
    # elements, replicated to all 4 lanes). Starts at zero.
    vpxor   %xmm2, %xmm2, %xmm2

    # rcx = n / 4  : number of full 4-element blocks
    # rdi = n & 3  : scalar tail element count
    movq    %rdi, %rcx
    shrq    $2, %rcx
    andq    $3, %rdi

.Lvec_loop:
    testq   %rcx, %rcx
    jz      .Lafter_vec

    # Per-block prefix sum of 4 qwords, carry added exactly once per lane:
    #   ymm0 = [a0, a1, a2, a3]
    #   step 1: within each 128-bit lane shift right by one qword and add:
    #           ymm0 = [a0, a0+a1, a2, a2+a3]
    #   step 2: broadcast qword1 (a0+a1), add:
    #           ymm1 = [junk, junk, a0+a1+a2, a0+a1+a2+a3]
    #   step 3: keep dwords 0-1 of ymm0, take dwords 2-3 from ymm1:
    #           ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
    #   step 4: add running carry broadcast to all lanes -> final block
    #           result; new carry = qword3 of that result.
    vmovdqu  (%rsi), %ymm0
    vpsrldq  $8, %ymm0, %ymm1
    vpaddq   %ymm1, %ymm0, %ymm0        # in-lane pairwise prefix
    vpermq   $0x55, %ymm0, %ymm1        # broadcast (a0+a1) to all lanes
    vpaddq   %ymm1, %ymm0, %ymm1        # low lane junk, high lane correct
    vpblendd $0xC0, %ymm1, %ymm0, %ymm0 # dwords 0-1 from ymm0 (qword0, qword1),
                                        # dwords 2-3 from ymm1 (qword2, qword3)
    vpaddq   %ymm2, %ymm0, %ymm0        # add carry to every lane
    vmovdqu  %ymm0, (%rdx)

    # new carry = grand total through this block = qword3 of result
    vpermq   $0xFF, %ymm0, %ymm2

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvec_loop

.Lafter_vec:
    # running scalar total so far = qword3 of last block (low qword of the
    # broadcast carry), or 0 if no vector blocks were processed.
    vmovq   %xmm2, %rax

    testq   %rdi, %rdi
    jz      .Ldone
.Ltail_loop:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .section .note.GNU-stack,"",@progbits
