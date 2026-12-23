/* bicg.S - x86-64 AVX implementation of bicg kernel */
.text
.globl bicg
.type bicg, @function
.align 16

bicg:
    /* Load seventh argument r from stack (return address at 0(%rsp)) */
    movq    8(%rsp), %r10          # r10 = r

    /* Compute vector loop limit r11 = m & -4 */
    movq    %rdi, %r11
    andq    $-4, %r11

    /* Clear s (size m) */
    vxorpd  %ymm0, %ymm0, %ymm0    # ymm0 = 0
    xorq    %rax, %rax             # j = 0
.Lclear_vec:
    cmpq    %r11, %rax
    jge     .Lclear_scalar
    vmovupd %ymm0, (%rcx, %rax, 8) # store 4 zeros
    addq    $4, %rax
    jmp     .Lclear_vec
.Lclear_scalar:
    cmpq    %rdi, %rax
    jge     .Lrow_loop
    vmovq   %xmm0, (%rcx, %rax, 8) # store one zero
    incq    %rax
    jmp     .Lclear_scalar

    /* Main loop over rows i = 0 .. n-1 */
.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2    # accumulator for q[i]
    vbroadcastsd (%r10), %ymm3     # ymm3 = r[i] replicated (all 4 lanes)

    xorq    %rax, %rax             # j = 0
.Lvec_loop:
    cmpq    %r11, %rax
    jge     .Lscalar_loop

    vmovupd (%rdx, %rax, 8), %ymm4 # A[i][j..j+3]
    vmovupd (%r9, %rax, 8), %ymm5  # p[j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5    # ymm5 = A * p
    vaddpd  %ymm5, %ymm2, %ymm2    # accumulate q[i]

    vmulpd  %ymm4, %ymm3, %ymm5    # ymm5 = A * r[i]
    vmovupd (%rcx, %rax, 8), %ymm4 # load s[j..j+3]
    vaddpd  %ymm5, %ymm4, %ymm4    # s += A * r[i]
    vmovupd %ymm4, (%rcx, %rax, 8) # store s

    addq    $4, %rax
    jmp     .Lvec_loop

.Lscalar_loop:
    cmpq    %rdi, %rax
    jge     .Lreduce

    vmovsd  (%rdx, %rax, 8), %xmm4 # A[i][j]
    vmovsd  (%r9, %rax, 8), %xmm5  # p[j]
    vmulsd  %xmm4, %xmm5, %xmm5    # A * p
    vaddsd  %xmm5, %xmm2, %xmm2    # accumulate q[i] (low lane)

    vmulsd  %xmm4, %xmm3, %xmm5    # A * r[i]  (xmm3 holds r[i] from broadcast)
    vmovsd  (%rcx, %rax, 8), %xmm4 # load s[j]
    vaddsd  %xmm5, %xmm4, %xmm4    # s[j] += A * r[i]
    vmovsd  %xmm4, (%rcx, %rax, 8) # store s

    incq    %rax
    jmp     .Lscalar_loop

.Lreduce:
    /* Horizontal sum of ymm2 -> xmm2 */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd       %xmm3, %xmm2, %xmm2
    vpermilpd    $1, %xmm2, %xmm3
    vaddsd       %xmm3, %xmm2, %xmm2

    vmovsd  %xmm2, (%r8)           # q[i] = dot product

    /* Advance pointers for next row */
    leaq    (%rdx, %rdi, 8), %rdx  # A += m * 8
    addq    $8, %r10               # r += 1
    addq    $8, %r8                # q += 1

    decq    %rsi
    jnz     .Lrow_loop

.Lexit:
    vzeroupper
    ret

.size bicg, .-bicg
