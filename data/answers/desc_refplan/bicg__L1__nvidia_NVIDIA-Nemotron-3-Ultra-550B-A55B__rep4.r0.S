.section .text
.globl bicg
.type bicg, @function

bicg:
    # Load 7th argument (r) from stack
    mov     8(%rsp), %r10           # r10 = r

    # Clear s (m elements) to zero
    mov     %rdi, %r11              # r11 = m
    and     $~3, %r11               # r11 = m & -4 (multiple of 4)
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = 0
    xor     %rax, %rax              # rax = column index j
    test    %r11, %r11
    jz      1f
clear_s_vec:
    vmovupd %ymm0, (%rcx, %rax, 8)  # store 4 zeros to s
    add     $4, %rax
    cmp     %r11, %rax
    jne     clear_s_vec
1:
    cmp     %rdi, %rax              # scalar remainder
    jge     2f
clear_s_scalar:
    vmovsd  %xmm0, (%rcx, %rax, 8)
    inc     %rax
    cmp     %rdi, %rax
    jne     clear_s_scalar
2:

    # Main loop over rows (n rows)
    test    %rsi, %rsi              # n in rsi
    jz      .Lend

.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2     # ymm2 = dot product accumulator
    vmovsd  (%r10), %xmm3           # load r[i]
    vbroadcastsd %xmm3, %ymm3       # ymm3 = broadcast r[i]
    xor     %rax, %rax              # j = 0
    test    %r11, %r11
    jz      .Lreduce                # skip vector part if m < 4

.Lvec_loop:
    # Load A[i][j..j+3] and p[j..j+3]
    vmovupd (%rdx, %rax, 8), %ymm4  # A row chunk
    vmovupd (%r9, %rax, 8), %ymm5   # p chunk
    # Accumulate dot product: ymm2 += ymm4 * ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # Update s: s[j..j+3] += A[i][j..j+3] * r[i]
    vmulpd  %ymm4, %ymm3, %ymm5     # ymm5 = A * r[i]
    vmovupd (%rcx, %rax, 8), %ymm4  # load current s chunk
    vaddpd  %ymm5, %ymm4, %ymm4     # add
    vmovupd %ymm4, (%rcx, %rax, 8)  # store back

    add     $4, %rax
    cmp     %r11, %rax
    jne     .Lvec_loop

.Lreduce:
    # Reduce ymm2 (4 partial sums) to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm4   # high 128 bits
    vaddpd  %xmm4, %xmm2, %xmm2     # add high to low
    vhaddpd %xmm2, %xmm2, %xmm2     # horizontal add -> total in low 64 bits

.Lscalar_loop:
    cmp     %rdi, %rax              # scalar tail (m - r11 elements)
    jge     .Lstore_q
.Lscalar_body:
    vmovsd  (%rdx, %rax, 8), %xmm4  # A[i][j]
    vmovsd  (%r9, %rax, 8), %xmm5   # p[j]
    vmulsd  %xmm4, %xmm5, %xmm5     # A * p
    vaddsd  %xmm5, %xmm2, %xmm2     # accumulate dot product

    vmulsd  %xmm3, %xmm4, %xmm5     # A * r[i] (xmm3 holds r[i] in low 64 bits)
    vmovsd  (%rcx, %rax, 8), %xmm6  # load s[j]
    vaddsd  %xmm5, %xmm6, %xmm6     # s[j] += A * r[i]
    vmovsd  %xmm6, (%rcx, %rax, 8)  # store s[j]

    inc     %rax
    jmp     .Lscalar_loop

.Lstore_q:
    vmovsd  %xmm2, (%r8)            # store q[i]

    # Advance to next row
    lea     (%rdx, %rdi, 8), %rdx   # A += m * 8
    add     $8, %r10                # r += 8
    add     $8, %r8                 # q += 8
    dec     %rsi                    # n--
    jnz     .Lrow_loop

.Lend:
    vzeroupper
    ret

.size bicg, .-bicg
