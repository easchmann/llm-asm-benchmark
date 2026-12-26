.section .text
.globl bicg
.type bicg, @function
bicg:
    # Load arguments
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # 7th argument r on stack at 8(%rsp)
    mov 8(%rsp), %r10          # r10 = r

    # Compute m & -4 for vector loop limit
    mov %rdi, %r11
    andq $-4, %r11             # r11 = m & -4

    # Zero s (length m)
    vxorpd %ymm0, %ymm0, %ymm0  # ymm0 = 0
    xor %rax, %rax              # rax = index j
    cmp %r11, %rax
    je 1f                       # skip vector zero if m < 4
2:
    vmovupd %ymm0, (%rcx,%rax,8)
    add $4, %rax
    cmp %r11, %rax
    jne 2b
1:
    cmp %rdi, %rax
    je 3f
4:
    movq $0, (%rcx,%rax,8)      # scalar zero (0.0)
    inc %rax
    cmp %rdi, %rax
    jne 4b
3:

    # Main row loop (rsi = n)
    # rdx = A (current row), r10 = r (current), r8 = q (current)
    # rcx = s (base), r9 = p (base), rdi = m, r11 = m & -4
row_loop:
    vxorpd %ymm2, %ymm2, %ymm2  # clear dot product accumulator
    vmovsd (%r10), %xmm10       # load r[i]
    vbroadcastsd %xmm10, %ymm3  # broadcast r[i] to ymm3

    xor %rax, %rax              # j = 0
    cmp %r11, %rax
    je scalar_part              # skip vector part if m < 4

vec_loop:
    # Load A[i][j..j+3] and p[j..j+3]
    vmovupd (%rdx,%rax,8), %ymm4
    vmovupd (%r9,%rax,8), %ymm5

    # ymm2 += A * p
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # s[j..j+3] += A * r[i]
    vmulpd %ymm4, %ymm3, %ymm5
    vaddpd (%rcx,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)

    add $4, %rax
    cmp %r11, %rax
    jne vec_loop

scalar_part:
    # Reduce ymm2 (4 doubles) to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm2, %xmm3, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2   # sum in low 64 bits of xmm2

    cmp %rdi, %rax
    je store_q

scalar_loop:
    # Load A[i][j] and p[j]
    vmovsd (%rdx,%rax,8), %xmm3
    vmovsd (%r9,%rax,8), %xmm4

    # q[i] += A[i][j] * p[j]
    vmulsd %xmm3, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2

    # s[j] += A[i][j] * r[i]
    vmulsd %xmm3, %xmm10, %xmm3
    vmovsd (%rcx,%rax,8), %xmm5
    vaddsd %xmm3, %xmm5, %xmm5
    vmovsd %xmm5, (%rcx,%rax,8)

    inc %rax
    cmp %rdi, %rax
    jne scalar_loop

store_q:
    vmovsd %xmm2, (%r8)         # store q[i]

    # Advance to next row
    lea (%rdx,%rdi,8), %rdx     # A += m * 8
    add $8, %r10                # r += 8
    add $8, %r8                 # q += 8

    dec %rsi
    jnz row_loop

    vzeroupper
    ret

.size bicg, .-bicg
