.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    /* System V AMD64 ABI:
     *   RDI = n (long)
     *   RSI = a (const long*)
     *   RDX = out (long*)
     * Return: void
     * Clobbers: RAX, RCX, R8, RSI, RDX, YMM0-YMM1, XMM0-XMM2
     */

    /* Vector loop: process 4 elements per iteration (256-bit) */
    movq    %rdi, %rcx            # rcx = n
    shrq    $2, %rcx              # rcx = n / 4
    jz      remainder             # if n < 4, skip vector loop

    xorq    %r8, %r8              # r8 = running carry (inter-chunk), initially 0

vector_loop:
    /* Load 4 elements (32 bytes) from a */
    vmovdqu (%rsi), %ymm0

    /* ---- Intra-vector inclusive scan (4 elements) ---- */
    /* Split YMM0 into two 128-bit lanes */
    vextracti128 $0, %ymm0, %xmm0         # low lane:  elements 0,1
    vextracti128 $1, %ymm0, %xmm1         # high lane: elements 2,3

    /* Scan low lane (2 elements) */
    vmovdqa %xmm0, %xmm2
    vpsrldq $8, %xmm2, %xmm2              # shift right 8 bytes -> [0, elem0]
    vpaddq %xmm2, %xmm0, %xmm0            # xmm0 = [elem0, elem0+elem1]

    /* Scan high lane (2 elements) */
    vmovdqa %xmm1, %xmm2
    vpsrldq $8, %xmm2, %xmm2              # [0, elem2]
    vpaddq %xmm2, %xmm1, %xmm1            # xmm1 = [elem2, elem2+elem3]

    /* Propagate low-lane carry (elem0+elem1) to high lane */
    vpunpckhqdq %xmm0, %xmm0, %xmm2       # xmm2 = [carry, carry]
    vpaddq %xmm2, %xmm1, %xmm1            # xmm1 = [elem2+carry, elem3+carry]

    /* Reassemble 256-bit vector with local prefix sums */
    vinserti128 $0, %xmm0, %ymm0, %ymm0
    vinserti128 $1, %xmm1, %ymm0, %ymm0

    /* ---- Add inter-chunk carry ---- */
    vmovq %r8, %xmm2
    vbroadcastq %xmm2, %ymm1              # broadcast carry to all 4 slots
    vpaddq %ymm1, %ymm0, %ymm0

    /* Store result to out */
    vmovdqu %ymm0, (%rdx)

    /* Update carry for next chunk: extract last element (index 3) */
    vextracti128 $1, %ymm0, %xmm2         # high lane
    vpextrq $1, %xmm2, %r8                # element 3 (index 1 in high lane)

    /* Advance pointers */
    addq    $32, %rsi
    addq    $32, %rdx

    /* Loop */
    decq    %rcx
    jnz     vector_loop

remainder:
    /* Remainder loop: handle 0-3 trailing elements */
    movq    %rdi, %rcx
    andq    $3, %rcx
    jz      done

rem_loop:
    movq    (%rsi), %rax
    addq    %r8, %rax
    movq    %rax, (%rdx)
    movq    %rax, %r8
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     rem_loop

done:
    ret
