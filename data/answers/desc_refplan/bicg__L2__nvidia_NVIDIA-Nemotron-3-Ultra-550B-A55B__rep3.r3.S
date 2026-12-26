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
    vxorpd  %ymm2, %ymm2, %ymm2    # accumulator for q[i] (vector part)
    vbroadcastsd (%r10), %ymm3     # ymm3 = r[i] replicated (all 4 lanes)
    vxorpd  %xmm4, %xmm4, %xmm4    # xmm4 = scalar accumulator for q[i]

    xorq    %rax, %rax             # j = 0
.Lvec_loop:
    cmpq    %r11, %rax
    jge     .Lscalar_loop

    vmovupd (%rdx, %rax, 8), %ymm4 # A[i][j..j+3]
    vmovupd (%r9, %rax, 8), %ymm5  # p[j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5    # ymm5 = A * p
    vaddpd  %ymm5, %ymm2, %ymm2    # accumulate q[i] (vector part)

    vmulpd  %ymm4, %ymm3, %ymm5    # ymm5 = A * r[i]
    vmovupd (%rcx, %rax, 8), %ymm4 # load s[j..j+3]
    vaddpd  %ymm5, %ymm4, %ymm4    # s += A * r[i]
    vmovupd %ymm4, (%rcx, %rax, 8) # store s

    addq    $4, %rax
    jmp     .Lvec_loop

.Lscalar_loop:
    cmpq    %rdi, %rax
    jge     .Lmerge_scalar

    vmovsd  (%rdx, %rax, 8), %xmm5 # A[i][j]
    vmovsd  (%r9, %rax, 8), %xmm6  # p[j]
    vmulsd  %xmm5, %xmm6, %xmm6    # A * p
    vaddsd  %xmm6, %xmm4, %xmm4    # scalar_sum += A*p

    vmulsd  %xmm5, %xmm3, %xmm6    # A * r[i]  (xmm3 holds r[i] from broadcast)
    vmovsd  (%rcx, %rax, 8), %xmm7 # load s[j]
    vaddsd  %xmm6, %xmm7, %xmm7    # s[j] += A * r[i]
    vmovsd  %xmm7, (%rcx, %rax, 8) # store s

    incq    %rax
    jmp     .Lscalar_loop

.Lmerge_scalar:
    /* Merge scalar sum (xmm4) into lane0 of ymm2, preserving lanes 1-3 */
    vextractf128 $0, %ymm2, %xmm5   # xmm5 = [lane0, lane1]
    vaddsd       %xmm4, %xmm5, %xmm5 # xmm5[0] += scalar_sum
    vinsertf128  $0, %xmm5, %ymm2, %ymm2 # ymm2 = [xmm5[0], xmm5[1], lane2, lane3]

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
