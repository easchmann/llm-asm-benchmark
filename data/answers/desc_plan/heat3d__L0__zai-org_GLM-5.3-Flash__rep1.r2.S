# heat3d -- 3D heat stencil, two sweeps per time step, AVX (256-bit) vectorization
# GNU assembler, AT&T syntax, x86-64 System V
#
# The .size directive must appear while still in .text (before the .rodata
# section switch), so that dot-heat3d is a constant expression.

    .section .rodata
    .align 8
.Lc125:
    .double 0.125

    .text
    .globl heat3d
    .type  heat3d, @function
    .align 16
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp

    # incoming: rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rdx, %r12          # r12 = src base (first sweep reads A)
    movq    %rcx, %r13          # r13 = dst base (first sweep writes B)
    movq    %rsi, %rbx          # rbx = n
    movq    %rdi, %r14          # r14 = tsteps (counts down)
    testq   %r14, %r14
    jz      .Ldone

    # row step (j stride) in bytes: 8*n
    movq    %rbx, %rbp
    shlq    $3, %rbp            # rbp = 8*n
    # plane step (i stride) in bytes: 8*n*n
    movq    %rbx, %r15
    imulq   %rbx, %r15
    shlq    $3, %r15            # r15 = 8*n*n

    # broadcast constant 0.125
    vbroadcastsd .Lc125(%rip), %ymm15

.Ltloop:
    movq    $2, 8(%rsp)         # phase counter: 2 sweeps per time step
.Lphase:
    # m = n - 2 (interior count per dimension)
    leaq    -2(%rbx), %rax
    movq    %rax, (%rsp)
    testq   %rax, %rax
    jle     .LsweepDone         # nothing to do (safe even for n < 3)
    xorl    %edx, %edx          # i counter: actual i = rdx + 1
.Li:
    xorl    %ecx, %ecx          # j counter: actual j = rcx + 1
.Lj:
    # base offsets for this (i, j) line
    leaq    1(%rdx), %r11
    imulq   %r15, %r11          # (i+1)*planeStep
    leaq    1(%rcx), %rsi
    imulq   %rbp, %rsi          # (j+1)*rowStep
    addq    %rsi, %r11          # r11 = line offset into the array
    movq    %r12, %rsi
    addq    %r11, %rsi
    addq    $8, %rsi            # rsi = pC   = &src[i][j][1]
    movq    %r13, %rdi
    addq    %r11, %rdi
    addq    $8, %rdi            # rdi = pOut = &dst[i][j][1]
    leaq    (%rsi,%r15), %r10   # r10 = &src[i+1][j][1]
    movq    %rsi, %r11
    subq    %r15, %r11          # r11 = &src[i-1][j][1]
    leaq    (%rsi,%rbp), %r8    # r8  = &src[i][j+1][1]
    movq    %rsi, %r9
    subq    %rbp, %r9           # r9  = &src[i][j-1][1]

    # ---- vector k loop: 4 elements per iteration ----
    movq    (%rsp), %rax
    sarq    $2, %rax            # number of full 4-wide blocks (m >> 2)
    testq   %rax, %rax
    jz      .Ltail
.Lkvec:
    vmovupd (%rsi), %ymm0       # center c
    vmovupd (%r10), %ymm1       # src[i+1][j][k..k+3]
    vmovupd (%r11), %ymm2       # src[i-1][j][k..k+3]
    vmovupd (%r8),  %ymm3       # src[i][j+1][k..k+3]
    vmovupd (%r9),  %ymm4       # src[i][j-1][k..k+3]
    vmovupd 8(%rsi), %ymm5      # src[i][j][k+1..k+4]  (overlapping unaligned load)
    vmovupd -8(%rsi), %ymm6     # src[i][j][k-1..k+2]  (overlapping unaligned load)
    vaddpd  %ymm0, %ymm0, %ymm7 # 2c (exact)
    vsubpd  %ymm7, %ymm1, %ymm8
    vaddpd  %ymm2, %ymm8, %ymm8
    vmulpd  %ymm15, %ymm8, %ymm8    # t1 (i direction)
    vsubpd  %ymm7, %ymm3, %ymm9
    vaddpd  %ymm4, %ymm9, %ymm9
    vmulpd  %ymm15, %ymm9, %ymm9    # t2 (j direction)
    vsubpd  %ymm7, %ymm5, %ymm10
    vaddpd  %ymm6, %ymm10, %ymm10
    vmulpd  %ymm15, %ymm10, %ymm10  # t3 (k direction)
    vaddpd  %ymm9, %ymm8, %ymm11
    vaddpd  %ymm10, %ymm11, %ymm11
    vaddpd  %ymm0, %ymm11, %ymm11   # (t1 + t2) + t3 + c, source order
    vmovupd %ymm11, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    addq    $32, %r10
    addq    $32, %r11
    addq    $32, %r8
    addq    $32, %r9
    decq    %rax
    jnz     .Lkvec

.Ltail:
    # ---- scalar tail: remaining m & 3 elements ----
    movq    (%rsp), %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Ljend
.Lktail:
    vmovsd  (%rsi), %xmm0
    vmovsd  (%r10), %xmm1
    vmovsd  (%r11), %xmm2
    vmovsd  (%r8),  %xmm3
    vmovsd  (%r9),  %xmm4
    vmovsd  8(%rsi), %xmm5
    vmovsd  -8(%rsi), %xmm6
    vaddsd  %xmm0, %xmm0, %xmm7
    vsubsd  %xmm7, %xmm1, %xmm8
    vaddsd  %xmm2, %xmm8, %xmm8
    vmulsd  %xmm15, %xmm8, %xmm8
    vsubsd  %xmm7, %xmm3, %xmm9
    vaddsd  %xmm4, %xmm9, %xmm9
    vmulsd  %xmm15, %xmm9, %xmm9
    vsubsd  %xmm7, %xmm5, %xmm10
    vaddsd  %xmm6, %xmm10, %xmm10
    vmulsd  %xmm15, %xmm10, %xmm10
    vaddsd  %xmm9, %xmm8, %xmm11
    vaddsd  %xmm10, %xmm11, %xmm11
    vaddsd  %xmm0, %xmm11, %xmm11
    vmovsd  %xmm11, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    addq    $8, %r10
    addq    $8, %r11
    addq    $8, %r8
    addq    $8, %r9
    decq    %rax
    jnz     .Lktail

.Ljend:
    incq    %rcx
    cmpq    (%rsp), %rcx
    jl      .Lj
    incq    %rdx
    cmpq    (%rsp), %rdx
    jl      .Li
.LsweepDone:
    xchgq   %r12, %r13          # swap src/dst for the second sweep
    decq    8(%rsp)
    jnz     .Lphase
    decq    %r14
    jnz     .Ltloop
.Ldone:
    vzeroupper
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   heat3d, .-heat3d    # still in .text: constant expression
