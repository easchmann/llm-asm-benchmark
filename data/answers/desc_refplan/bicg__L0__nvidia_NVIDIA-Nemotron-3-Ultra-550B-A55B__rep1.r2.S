.section .text
.globl bicg
.type bicg, @function
bicg:
    # Load arguments (System V ABI)
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # 7th argument r is at 8(%rsp)
    mov     8(%rsp), %r10          # r pointer

    # Compute m & -4 (largest multiple of 4 <= m)
    mov     %rdi, %r11
    and     $-4, %r11              # r11 = m & -4

    # Clear s array (length m)
    vxorpd  %ymm0, %ymm0, %ymm0    # ymm0 = 0
    xor     %rax, %rax             # index = 0
    test    %r11, %r11
    jz      1f                     # skip vector clear if m < 4
0:  vmovupd %ymm0, (%rcx, %rax, 8) # store 4 zeros
    add     $4, %rax
    cmp     %r11, %rax
    jne     0b
1:  cmp     %rdi, %rax             # rax = m & -4
    je      3f                     # done if m multiple of 4
2:  vmovsd  %xmm0, (%rcx, %rax, 8) # scalar clear remaining
    inc     %rax
    cmp     %rdi, %rax
    jne     2b

3:  # Outer loop over rows (n iterations)
    test    %rsi, %rsi
    jz      9f                     # n >= 1 per problem, but safe
    jmp     row_start              # process first row without advancing pointers

row_loop:
    # Advance to next row
    lea     (%rdx, %rdi, 8), %rdx  # A += m*8 (next row)
    add     $8, %r10               # r += 8
    add     $8, %r8                # q += 8
    dec     %rsi
    jz      9f                     # exit if no more rows

row_start:
    # Initialize per-row accumulators
    vxorpd  %ymm2, %ymm2, %ymm2    # ymm2 = 0 (dot product accumulator)
    vmovsd  (%r10), %xmm3          # load r[i]
    vbroadcastsd %xmm3, %ymm3      # ymm3 = [r[i], r[i], r[i], r[i]]

    # Vectorized inner loop (4 columns at a time)
    test    %r11, %r11
    jz      scalar_loop            # skip if m < 4
    xor     %rax, %rax             # j = 0
vector_loop:
    vmovupd (%rdx, %rax, 8), %ymm4     # load A[i][j..j+3]
    vmovupd (%r9, %rax, 8), %ymm5      # load p[j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5        # ymm5 = A * p
    vaddpd  %ymm5, %ymm2, %ymm2        # accumulate dot product

    vmulpd  %ymm4, %ymm3, %ymm5        # ymm5 = A * r[i]
    vmovupd (%rcx, %rax, 8), %ymm6     # load s[j..j+3]
    vaddpd  %ymm5, %ymm6, %ymm6        # ymm6 += ymm5
    vmovupd %ymm6, (%rcx, %rax, 8)     # store back to s

    add     $4, %rax
    cmp     %r11, %rax
    jne     vector_loop

scalar_loop:
    # Reduce ymm2 (4 partial sums) to scalar in xmm0
    vextractf128 $1, %ymm2, %xmm1      # high 128 bits
    vaddpd  %xmm1, %xmm2, %xmm0        # xmm0 = low + high
    vhaddpd %xmm0, %xmm0, %xmm0        # horizontal add -> sum in both lanes

    # Scalar tail (columns from m& -4 to m-1)
    mov     %r11, %rax
    cmp     %rdi, %rax
    je      store_q                    # no tail if m multiple of 4

scalar_body:
    vmovsd  (%rdx, %rax, 8), %xmm1     # A[i][j]
    vmovsd  (%r9, %rax, 8), %xmm4      # p[j]
    vmulsd  %xmm1, %xmm4, %xmm4        # A * p
    vaddsd  %xmm4, %xmm0, %xmm0        # accumulate dot product

    vmulsd  %xmm1, %xmm3, %xmm1        # A * r[i] (xmm3 holds r[i])
    vmovsd  (%rcx, %rax, 8), %xmm2     # load s[j]
    vaddsd  %xmm1, %xmm2, %xmm2        # xmm2 += xmm1
    vmovsd  %xmm2, (%rcx, %rax, 8)     # store back to s

    inc     %rax
    cmp     %rdi, %rax
    jne     scalar_body

store_q:
    vmovsd  %xmm0, (%r8)               # q[i] = dot product
    jmp     row_loop

9:  vzeroupper
    ret

.size bicg, .-bicg
