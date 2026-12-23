.section .text
.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) from stack
    movq    8(%rsp), %r10          # r10 = r

    # Compute m & -4 for vector loop bound
    mov     %rdi, %r11             # r11 = m
    and     $-4, %r11              # r11 = m & -4

    # Clear s array (size m)
    vxorpd  %ymm0, %ymm0, %ymm0    # ymm0 = 0
    xor     %rax, %rax             # j = 0
    cmp     %r11, %rax
    jge     .Lclear_scalar
.Lclear_vector:
    vmovupd %ymm0, (%rcx,%rax,8)   # store 4 zeros to s[j]
    add     $4, %rax
    cmp     %r11, %rax
    jl      .Lclear_vector
.Lclear_scalar:
    cmp     %rdi, %rax
    jge     .Lclear_done
    movq    $0, (%rcx,%rax,8)      # scalar store zero
    add     $1, %rax
    jmp     .Lclear_scalar
.Lclear_done:

    # Outer loop over rows (n rows)
    test    %rsi, %rsi
    jz      .Lend                  # n == 0 (should not happen per spec)

.Lrow_loop:
    # Broadcast r[i] to ymm3
    vbroadcastsd (%r10), %ymm3     # ymm3 = r[i] in all 4 lanes
    # Initialize dot product accumulator
    vxorpd  %ymm2, %ymm2, %ymm2    # ymm2 = 0

    # Vector inner loop over columns (step 4)
    xor     %rax, %rax             # j = 0
    cmp     %r11, %rax
    jge     .Lscalar_loop
.Lvector_loop:
    # Load A[i][j..j+3]
    vmovupd (%rdx,%rax,8), %ymm4
    # Load p[j..j+3]
    vmovupd (%r9,%rax,8), %ymm5
    # ymm5 = A * p
    vmulpd  %ymm4, %ymm5, %ymm5
    # ymm2 += ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # Load s[j..j+3]
    vmovupd (%rcx,%rax,8), %ymm5
    # ymm4 = A * r[i]
    vmulpd  %ymm3, %ymm4, %ymm4
    # ymm4 += s
    vaddpd  %ymm5, %ymm4, %ymm4
    # Store s[j..j+3]
    vmovupd %ymm4, (%rcx,%rax,8)

    add     $4, %rax
    cmp     %r11, %rax
    jl      .Lvector_loop

.Lscalar_loop:
    # Reduce vector accumulator ymm2 to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm4  # xmm4 = high 128 bits of ymm2
    vaddpd  %xmm4, %xmm2, %xmm2    # xmm2 = low + high
    vhaddpd %xmm2, %xmm2, %xmm2    # xmm2 = sum of 4 lanes (low 64 bits hold total)

    # Scalar loop for remaining columns (j from r11 to m-1)
    cmp     %rdi, %rax
    jge     .Lstore_q
.Lscalar_body:
    # Load A[i][j]
    vmovsd  (%rdx,%rax,8), %xmm4
    # Load p[j]
    vmovsd  (%r9,%rax,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2    # accumulate dot product

    # Load s[j]
    vmovsd  (%rcx,%rax,8), %xmm5
    # xmm4 = A * r[i] (xmm3 is low 64 bits of ymm3, holds r[i])
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm5, %xmm4, %xmm4
    # Store s[j]
    vmovsd  %xmm4, (%rcx,%rax,8)

    add     $1, %rax
    cmp     %rdi, %rax
    jl      .Lscalar_body

.Lstore_q:
    vmovsd  %xmm2, (%r8)           # store q[i]

    # Advance pointers for next row
    leaq    (%rdx,%rdi,8), %rdx    # A += m * 8 (next row)
    add     $8, %r10               # r += 1
    add     $8, %r8                # q += 1

    dec     %rsi
    jnz     .Lrow_loop

.Lend:
    vzeroupper
    ret
