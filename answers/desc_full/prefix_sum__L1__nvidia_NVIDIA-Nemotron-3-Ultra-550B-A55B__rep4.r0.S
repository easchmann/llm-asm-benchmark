.globl prefix_sum
.prefix_sum:
prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    mov     r9, rdi            # save n
    xor     r8, r8             # carry = 0
    mov     rax, rdi
    shr     rax, 3             # rax = n / 8 (number of 8-element chunks)
    jz      .L_remainder

.L_main_loop:
    /* Process 4 pairs (8 elements) per iteration */
    /* Pair 1 */
    vmovdqu xmm0, [rsi]
    vpsrldq xmm1, xmm0, 8
    vpaddq  xmm0, xmm0, xmm1
    vmovq   xmm1, r8
    vpunpcklqdq xmm1, xmm1
    vpaddq  xmm0, xmm0, xmm1
    vmovdqu [rdx], xmm0
    vpsrldq xmm1, xmm0, 8
    vmovq   r8, xmm1

    /* Pair 2 */
    vmovdqu xmm0, [rsi+16]
    vpsrldq xmm1, xmm0, 8
    vpaddq  xmm0, xmm0, xmm1
    vmovq   xmm1, r8
    vpunpcklqdq xmm1, xmm1
    vpaddq  xmm0, xmm0, xmm1
    vmovdqu [rdx+16], xmm0
    vpsrldq xmm1, xmm0, 8
    vmovq   r8, xmm1

    /* Pair 3 */
    vmovdqu xmm0, [rsi+32]
    vpsrldq xmm1, xmm0, 8
    vpaddq  xmm0, xmm0, xmm1
    vmovq   xmm1, r8
    vpunpcklqdq xmm1, xmm1
    vpaddq  xmm0, xmm0, xmm1
    vmovdqu [rdx+32], xmm0
    vpsrldq xmm1, xmm0, 8
    vmovq   r8, xmm1

    /* Pair 4 */
    vmovdqu xmm0, [rsi+48]
    vpsrldq xmm1, xmm0, 8
    vpaddq  xmm0, xmm0, xmm1
    vmovq   xmm1, r8
    vpunpcklqdq xmm1, xmm1
    vpaddq  xmm0, xmm0, xmm1
    vmovdqu [rdx+48], xmm0
    vpsrldq xmm1, xmm0, 8
    vmovq   r8, xmm1

    add     rsi, 64
    add     rdx, 64
    dec     rax
    jnz     .L_main_loop

.L_remainder:
    mov     rcx, r9
    and     rcx, 7             # rcx = n % 8
    jz      .L_done
    shr     rcx, 1             # number of pairs in remainder
    jz      .L_check_odd

.L_rem_pair_loop:
    vmovdqu xmm0, [rsi]
    vpsrldq xmm1, xmm0, 8
    vpaddq  xmm0, xmm0, xmm1
    vmovq   xmm1, r8
    vpunpcklqdq xmm1, xmm1
    vpaddq  xmm0, xmm0, xmm1
    vmovdqu [rdx], xmm0
    vpsrldq xmm1, xmm0, 8
    vmovq   r8, xmm1
    add     rsi, 16
    add     rdx, 16
    dec     rcx
    jnz     .L_rem_pair_loop

.L_check_odd:
    test    r9, 1
    jz      .L_done
    mov     rax, [rsi]
    add     rax, r8
    mov     [rdx], rax

.L_done:
    vzeroupper
    ret
