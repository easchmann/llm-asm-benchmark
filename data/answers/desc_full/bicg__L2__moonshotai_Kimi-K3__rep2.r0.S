/*
 * bicg:  s = A^T r   (length m)
 *        q = A p     (length n)
 *
 * Arguments (System V AMD64):
 *   rdi = m
 *   rsi = n
 *   rdx = A   (n x m, row-major, A[i*m + j])
 *   rcx = s   (length m, output)
 *   r8  = q   (length n, output)
 *   r9  = p   (length m)
 *   8(%rsp) = r (length n)
 *
 * Uses only SSE2/AVX/AVX2 instructions.  No calls, no stack frame,
 * only caller-saved registers.
 */

    .text
    .globl  bicg
    .type   bicg, @function

bicg:
    movq    8(%rsp), %r10       # r10 = r (7th argument)

    /*---------------- s = 0 ----------------*/
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax          # rax = byte offset into s
    movq    %rdi, %r11
    shrq    $2, %r11            # number of 4-double blocks
    testq   %r11, %r11
    je      .Lzs_tail
.Lzs_vec:
    vmovupd %ymm2, (%rcx,%rax)
    addq    $32, %rax
    decq    %r11
    jne     .Lzs_vec
.Lzs_tail:
    movq    %rdi, %r11
    andq    $3, %r11            # remaining doubles
    je      .Lzs_done
.Lzs_tloop:
    vmovsd  %xmm2, (%rcx,%rax)
    addq    $8, %rax
    decq    %r11
    jne     .Lzs_tloop
.Lzs_done:

    /*---------------- main loop over rows i = 0 .. n-1 ----------------*/
    /* rdx = &A[i][0], r10 = &r[i], r8 = &q[i]  (advanced each row)     */
.Lrow:
    vbroadcastsd (%r10), %ymm1  # ymm1 = r[i] (all lanes)
    vxorpd  %ymm0, %ymm0, %ymm0 # q accumulator (4 lanes)
    vxorpd  %xmm6, %xmm6, %xmm6 # q tail accumulator (scalar)
    xorl    %eax, %eax          # rax = column byte offset
    movq    %rdi, %r11
    shrq    $2, %r11            # blocks of 4 columns
    testq   %r11, %r11
    je      .Ltail

.Lvec:                          # for j in blocks of 4
    vmovupd (%rdx,%rax), %ymm3  # ymm3 = A[i][j..j+3]
    vmulpd  %ymm1, %ymm3, %ymm4 # A[i][j]*r[i]
    vaddpd  (%rcx,%rax), %ymm4, %ymm5
    vmovupd %ymm5, (%rcx,%rax)  # s[j] += A[i][j]*r[i]
    vmulpd  (%r9,%rax), %ymm3, %ymm4    # A[i][j]*p[j]
    vaddpd  %ymm4, %ymm0, %ymm0 # q accumulator
    addq    $32, %rax
    decq    %r11
    jne     .Lvec

.Ltail:                         # remaining m % 4 columns
    movq    %rdi, %r11
    andq    $3, %r11
    je      .Lreduce
.Ltloop:
    vmovsd  (%rdx,%rax), %xmm3  # A[i][j]
    vmulsd  %xmm1, %xmm3, %xmm4 # A[i][j]*r[i]  (low lane of ymm1 = r[i])
    vaddsd  (%rcx,%rax), %xmm4, %xmm5
    vmovsd  %xmm5, (%rcx,%rax)  # s[j] += A[i][j]*r[i]
    vmulsd  (%r9,%rax), %xmm3, %xmm4    # A[i][j]*p[j]
    vaddsd  %xmm4, %xmm6, %xmm6
    addq    $8, %rax
    decq    %r11
    jne     .Ltloop

.Lreduce:                       # horizontal sum of ymm0, add xmm6
    vextractf128 $1, %ymm0, %xmm3
    vaddpd  %xmm3, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)        # q[i] = sum_j A[i][j]*p[j]

    /* advance to next row */
    leaq    (%rdx,%rdi,8), %rdx # A += m doubles
    addq    $8, %r8             # next q[i]
    addq    $8, %r10            # next r[i]
    decq    %rsi                # rows remaining
    jne     .Lrow

    vzeroupper
    ret

    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
