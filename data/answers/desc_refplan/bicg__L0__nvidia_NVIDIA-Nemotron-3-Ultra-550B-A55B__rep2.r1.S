.section .text
.globl bicg
.type bicg, @function
bicg:
    /* Load 7th argument r from stack */
    movq    8(%rsp), %r10          # r10 = r

    /* Clear s[0..m-1] = 0.0 */
    movq    %rdi, %r11             # r11 = m
    andq    $-4, %r11              # r11 = m & -4 (vector loop limit)
    vxorpd  %ymm0, %ymm0, %ymm0    # ymm0 = 0
    xorq    %rax, %rax             # j = 0
    testq   %r11, %r11
    jz      1f                     # skip vector clear if m < 4
2:
    vmovupd %ymm0, (%rcx,%rax,8)   # store 4 zeros to s[j]
    addq    $4, %rax
    cmpq    %r11, %rax
    jl      2b
1:
    cmpq    %rdi, %rax             # scalar tail clear
    jge     3f
4:
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      4b

    /* Outer loop over rows i = 0..n-1 */
3:
    testq   %rsi, %rsi             # n in rsi
    jz      .Lend                  # n >= 1 guaranteed, but safe

.Louter_loop:
    /* Broadcast r[i] to ymm3 */
    vmovsd  (%r10), %xmm3          # load r[i]
    vbroadcastsd %xmm3, %ymm3      # ymm3 = [r[i], r[i], r[i], r[i]]

    /* Clear q accumulator ymm2 */
    vxorpd  %ymm2, %ymm2, %ymm2

    /* Vectorized inner loop j = 0..m-1 step 4 */
    xorq    %rax, %rax             # j = 0
    cmpq    %r11, %rax
    jge     .Lhorizontal_sum

.Lvector_loop:
    /* Load A[i][j..j+3] */
    vmovupd (%rdx,%rax,8), %ymm4
    /* Load p[j..j+3] */
    vmovupd (%r9,%rax,8), %ymm5
    /* ymm2 += ymm4 * ymm5  (q accumulator) */
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    /* Load s[j..j+3] */
    vmovupd (%rcx,%rax,8), %ymm5
    /* ymm5 += ymm4 * ymm3  (s update) */
    vmulpd  %ymm4, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm5, %ymm5
    /* Store s[j..j+3] */
    vmovupd %ymm5, (%rcx,%rax,8)

    addq    $4, %rax
    cmpq    %r11, %rax
    jl      .Lvector_loop

.Lhorizontal_sum:
    /* Reduce ymm2 to scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm4  # high 128 bits
    vaddpd  %xmm4, %xmm2, %xmm2    # add low + high
    vhaddpd %xmm2, %xmm2, %xmm2    # hadd -> sum in low lane

    /* Scalar tail loop for remaining columns */
    cmpq    %rdi, %rax
    jge     .Lstore_q

.Lscalar_loop:
    vmovsd  (%rdx,%rax,8), %xmm4       # A[i][j]
    vmovsd  (%r9,%rax,8), %xmm5        # p[j]
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2        # accumulate q in xmm2

    vmovsd  (%rcx,%rax,8), %xmm5       # s[j]
    vmulsd  %xmm4, %xmm3, %xmm4        # A * r[i] (xmm3 low lane = r[i])
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx,%rax,8)       # store s[j]

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lscalar_loop

.Lstore_q:
    vmovsd  %xmm2, (%r8)               # q[i] = sum

    /* Advance to next row */
    leaq    (%rdx,%rdi,8), %rdx        # A += m * 8
    addq    $8, %r10                   # r += 8
    addq    $8, %r8                    # q += 8

    decq    %rsi
    jnz     .Louter_loop

.Lend:
    vzeroupper
    ret
.size bicg, .-bicg
