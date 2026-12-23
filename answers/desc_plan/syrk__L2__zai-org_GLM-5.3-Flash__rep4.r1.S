    .text
    .p2align 4
    .globl syrk
    .type syrk, @function

syrk:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdx, %r12          # r12 = C
    movq  %rcx, %r13          # r13 = A
    movq  %rsi, %r14          # r14 = m
    movq  %rdi, %r15          # r15 = n
    movq  %rsi, %r10
    shlq  $3, %r10            # r10 = 8*m : A row stride in bytes

    vbroadcastsd %xmm0, %ymm0 # ymm0 = alpha broadcast (AVX2 reg form)
    vbroadcastsd %xmm1, %ymm1 # ymm1 = beta broadcast (AVX2 reg form)

    xorl  %ebx, %ebx          # i = 0
    movq  %r12, %rdi          # rdi = &C[i][0], running C row pointer
    movq  %r13, %r11          # r11 = &A[i][0], running A row pointer

.Lrow:
    movq  %rdi, %rsi          # rsi = &C[i][0], advanced 4 doubles per chunk
    movq  %r13, %r8           # r8 = &A[c0][0], c0 = 0 for this row
    leaq  1(%rbx), %r9
    shrq  $2, %r9             # r9 = full 4-column chunks = (i+1) >> 2
    testq %r9, %r9
    je    .Lremainder

.Lchunk:
    vpxor %xmm2, %xmm2, %xmm2 # S = 0 (4 lanes: columns c0..c0+3)
    movq  %r11, %rbp
    subq  %r8, %rbp           # rbp = &A[i][0] - &A[c0][0]
    movq  %r14, %rax
    andq  $-4, %rax
    shlq  $3, %rax            # rax = 8*(m & ~3) bytes of full k-blocks
    movq  %r8, %rdx           # rdx = &A[c0][k]
    je    .Lkdone             # m < 4 : no full k-blocks

.Lkblock:
    vmovupd (%rdx), %ymm4            # A[c0+0][k..k+3]
    leaq   (%rdx,%r10), %rcx
    vmovupd (%rcx), %ymm5            # A[c0+1][k..k+3]
    leaq   (%rcx,%r10), %rcx
    vmovupd (%rcx), %ymm6            # A[c0+2][k..k+3]
    leaq   (%rcx,%r10), %rcx
    vmovupd (%rcx), %ymm7            # A[c0+3][k..k+3]

    leaq   (%rdx,%rbp), %rcx         # rcx = &A[i][k]

    vunpcklpd %ymm5, %ymm4, %ymm8
    vunpckhpd %ymm5, %ymm4, %ymm9
    vunpcklpd %ymm7, %ymm6, %ymm10
    vunpckhpd %ymm7, %ymm6, %ymm11
    vperm2f128 $0x20, %ymm10, %ymm8, %ymm4   # column k+0 of rows c0..c0+3
    vperm2f128 $0x20, %ymm11, %ymm9, %ymm5   # k+1
    vperm2f128 $0x31, %ymm10, %ymm8, %ymm6   # k+2
    vperm2f128 $0x31, %ymm11, %ymm9, %ymm7   # k+3

    vbroadcastsd (%rcx), %ymm12
    vmulpd %ymm12, %ymm4, %ymm13
    vaddpd %ymm13, %ymm2, %ymm2
    vbroadcastsd 8(%rcx), %ymm12
    vmulpd %ymm12, %ymm5, %ymm13
    vaddpd %ymm13, %ymm2, %ymm2
    vbroadcastsd 16(%rcx), %ymm12
    vmulpd %ymm12, %ymm6, %ymm13
    vaddpd %ymm13, %ymm2, %ymm2
    vbroadcastsd 24(%rcx), %ymm12
    vmulpd %ymm12, %ymm7, %ymm13
    vaddpd %ymm13, %ymm2, %ymm2

    addq  $32, %rdx
    subq  $32, %rax
    jne   .Lkblock

.Lkdone:
    movq  %r14, %rax
    andl  $3, %eax            # k-tail length (m & 3)
    je    .Lfin
    vpxor %xmm8, %xmm8, %xmm8
    vpxor %xmm9, %xmm9, %xmm9
    vpxor %xmm10, %xmm10, %xmm10
    vpxor %xmm11, %xmm11, %xmm11
.Lktail:
    vmovsd (%rdx,%rbp), %xmm12          # a = A[i][k]
    vmovsd (%rdx), %xmm13               # A[c0+0][k]
    vmulsd %xmm12, %xmm13, %xmm13
    vaddsd %xmm13, %xmm8, %xmm8
    leaq   (%rdx,%r10), %rcx
    vmovsd (%rcx), %xmm13               # A[c0+1][k]
    vmulsd %xmm12, %xmm13, %xmm13
    vaddsd %xmm13, %xmm9, %xmm9
    leaq   (%rdx,%r10,2), %rcx
    vmovsd (%rcx), %xmm13               # A[c0+2][k]
    vmulsd %xmm12, %xmm13, %xmm13
    vaddsd %xmm13, %xmm10, %xmm10
    leaq   (%rcx,%r10), %rcx
    vmovsd (%rcx), %xmm13               # A[c0+3][k]
    vmulsd %xmm12, %xmm13, %xmm13
    vaddsd %xmm13, %xmm11, %xmm11
    addq  $8, %rdx
    decq  %rax
    jne   .Lktail
    vunpcklpd %xmm9, %xmm8, %xmm4       # [s0, s1]
    vunpcklpd %xmm11, %xmm10, %xmm5     # [s2, s3]
    vperm2f128 $0x20, %ymm5, %ymm4, %ymm6   # [s0, s1, s2, s3]
    vaddpd %ymm6, %ymm2, %ymm2
.Lfin:
    vmovupd (%rsi), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3          # beta * C
    vmulpd %ymm0, %ymm2, %ymm2          # alpha * dot
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi)
    leaq   (%r8,%r10,4), %r8            # next chunk: c0 += 4 rows (32*m bytes)
    addq  $32, %rsi
    decq  %r9
    jne   .Lchunk

.Lremainder:
    leaq  1(%rbx), %r9
    andl  $3, %r9d            # remaining columns j = 4*((i+1)>>2) .. i
    je    .Lnextrow
    movq  %r8, %rdx           # rdx = &A[j][0]
.Lremcol:
    vpxor %xmm10, %xmm10, %xmm10
    movq  %r14, %rcx
    xorl  %eax, %eax
.Lremk:
    vmovsd (%rdx,%rax), %xmm8           # A[j][k]
    vmovsd (%r11,%rax), %xmm9           # A[i][k]
    vmulsd %xmm9, %xmm8, %xmm8
    vaddsd %xmm8, %xmm10, %xmm10
    addq  $8, %rax
    decq  %rcx
    jne   .Lremk
    vmulsd %xmm0, %xmm10, %xmm10        # alpha * s
    vmovsd (%rsi), %xmm9
    vmulsd %xmm1, %xmm9, %xmm9          # beta * C[i][j]
    vaddsd %xmm10, %xmm9, %xmm9
    vmovsd %xmm9, (%rsi)
    addq  %r10, %rdx                    # next column j: advance one A row
    addq  $8, %rsi
    decq  %r9
    jne   .Lremcol

.Lnextrow:
    leaq  0(,%r15,8), %r9               # 8*n
    addq  %r9, %rdi
    addq  %r10, %r11
    incq  %rbx
    cmpq  %r15, %rbx
    jb    .Lrow

    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

    .size syrk, .-syrk
