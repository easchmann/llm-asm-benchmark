# void prefix_sum(long n, const long *a, long *out)
# out[i] = a[0] + a[1] + ... + a[i]
#
# System V AMD64: rdi = n, rsi = a, rdx = out
# Uses AVX2 (integer vector ops), no AVX-512, no calls.

    .text
    .globl prefix_sum
    .p2align 4
prefix_sum:
    # ymm3 = broadcast carry (running total of all previously processed
    # elements, replicated to all 4 lanes). Starts at zero.
    vpxor   %xmm3, %xmm3, %xmm3

    # rcx = n / 4  : number of full 4-element blocks
    # rdi = n & 3  : scalar tail element count
    movq    %rdi, %rcx
    shrq    $2, %rcx
    andq    $3, %rdi

    # Preload `a` walking pointer into r10 to keep addressing simple
    # (rsi/rdx advance by 32 bytes per block, 8 bytes per tail element).

.Lvec_loop:
    testq   %rcx, %rcx
    jz      .Lafter_vec

    # per-block prefix sum of 4 qwords:
    #   step 1: add previous block carry to all lanes
    #   step 2: in-lane (128-bit) prefix: t = shift-right-by-one-qword(s); s += t
    #   step 2 (cont.)      lane0 = [e0, e0+e1], lane1 = [e2, e2+e3]
    #   step 3: cross-lane carry: broadcast qword1 (e0+e1) and add, then
    #           blend so only the high 128-bit lane receives it
    #   result       = [e0, e0+e1, e0+e1+e2, e0+e1+e2+e3]
    vmovdqu  (%rsi), %ymm0
    vpaddq   %ymm3, %ymm0, %ymm0
    vpsrldq  $8, %ymm0, %ymm1
    vpaddq   %ymm1, %ymm0, %ymm0        # in-lane prefix
    vpermq   $0x55, %ymm0, %ymm1        # broadcast lane-0 total
    vpaddq   %ymm1, %ymm0, %ymm1
    vpblendd $0xF0, %ymm1, %ymm0, %ymm0 # keep low lane from p, high lane from p+bcast
    vmovdqu  %ymm0, (%rdx)

    # new carry = total of this block = qword3 of result
    vpermq   $0xFF, %ymm0, %ymm3

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvec_loop

.Lafter_vec:
    # running scalar total so far = qword3 of last block (or 0 if no blocks)
    vpextrq $0, %ymm3, %rax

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
