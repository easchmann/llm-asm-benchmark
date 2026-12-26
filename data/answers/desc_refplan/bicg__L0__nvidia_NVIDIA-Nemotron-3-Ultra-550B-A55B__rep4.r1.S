.text
.globl bicg
.type bicg, @function
bicg:
    /* Load 7th argument (r) from stack */
    mov 8(%rsp), %r10          # r10 = r

    /* rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p */

    /* Clear s[0..m-1] = 0.0 */
    vxorpd %ymm0, %ymm0, %ymm0     # ymm0 = 0
    mov %rdi, %r11                 # r11 = m
    and $~3, %r11                  # r11 = m & -4 (multiple of 4)
    xor %rax, %rax                 # j = 0
    test %r11, %r11
    jz 1f
.Lclear_vec:
    vmovupd %ymm0, (%rcx, %rax, 8)
    add $4, %rax
    cmp %r11, %rax
    jne .Lclear_vec
1:
    cmp %rdi, %rax
    jge 2f
.Lclear_scalar:
    vmovsd %xmm0, (%rcx, %rax, 8)
    inc %rax
    cmp %rdi, %rax
    jne .Lclear_scalar

    /* Loop over rows i = 0 .. n-1 */
2:
    test %rsi, %rsi
    jz .Lend

.Lrow_loop:
    vxorpd %ymm2, %ymm2, %ymm2          # ymm2 = 0 (vector accumulator for q[i])
    vbroadcastsd (%r10), %ymm3          # ymm3 = broadcast r[i]
    vmovsd (%r10), %xmm5                # xmm5 = r[i] (scalar for tail)
    xor %rax, %rax                      # j = 0

    test %r11, %r11
    jz .Lreduce

.Lvec_loop:
    vmovupd (%rdx, %rax, 8), %ymm4      # ymm4 = A[i][j..j+3]
    vmovupd (%r9, %rax, 8), %ymm5       # ymm5 = p[j..j+3]
    vmulpd %ymm4, %ymm5, %ymm5          # ymm5 = A * p
    vaddpd %ymm5, %ymm2, %ymm2          # ymm2 += A * p

    vmulpd %ymm4, %ymm3, %ymm5          # ymm5 = A * r[i]
    vaddpd (%rcx, %rax, 8), %ymm5, %ymm5 # ymm5 += s[j..j+3]
    vmovupd %ymm5, (%rcx, %rax, 8)      # s[j..j+3] = ymm5

    add $4, %rax
    cmp %r11, %rax
    jne .Lvec_loop

.Lreduce:
    /* Horizontal sum of ymm2 -> xmm2 */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2         # sum in low 64 bits of xmm2

.Lscalar_loop:
    cmp %rdi, %rax
    jge .Lscalar_done
    vmovsd (%rdx, %rax, 8), %xmm3       # xmm3 = A[i][j]
    vmovsd (%r9, %rax, 8), %xmm4        # xmm4 = p[j]
    vmulsd %xmm3, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2          # scalar q accumulation

    vmulsd %xmm3, %xmm5, %xmm4          # xmm4 = A[i][j] * r[i]
    vaddsd (%rcx, %rax, 8), %xmm4, %xmm4 # xmm4 += s[j]
    vmovsd %xmm4, (%rcx, %rax, 8)       # s[j] = xmm4

    inc %rax
    jmp .Lscalar_loop

.Lscalar_done:
    vmovsd %xmm2, (%r8)                 # q[i] = sum

    /* Advance to next row */
    lea (%rdx, %rdi, 8), %rdx           # A += m*8
    add $8, %r10                        # r++
    add $8, %r8                         # q++

    dec %rsi
    jnz .Lrow_loop

.Lend:
    vzeroupper
    ret
.size bicg, .-bicg
