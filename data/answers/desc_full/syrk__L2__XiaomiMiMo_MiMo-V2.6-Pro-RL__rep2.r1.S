    .text
    .globl  syrk
    .type   syrk, @function
    .align  16
syrk:
    pushq   %rbx                       # callee-saved regs used as scratch
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp
    vmovsd  %xmm0, 0(%rsp)             # keep alpha
    vmovsd  %xmm1, 8(%rsp)             # keep beta

    movq    %rsi, %r12
    shlq    $3, %r12                   # r12 = 8*m, row stride of A
    movq    %rdi, %r13
    shlq    $3, %r13                   # r13 = 8*n, row stride of C

    testq   %rdi, %rdi                 # n >= 1 by spec, but be safe
    jle     .Ldone

    movq    %rcx, %r8                  # r8 = &A[i][0]
    movq    %rdx, %r9                  # r9 = &C[i][0]
    xorl    %r14d, %r14d               # i = 0

.Lrow:                                 # for i = 0 .. n-1
    movq    %rcx, %r10                 # r10 = &A[j][0]
    movq    %r9,  %r11                 # r11 = &C[i][j]
    xorl    %r15d, %r15d               # j = 0

.Lcol:                                 # for j = 0 .. i
    vxorpd  %ymm0,  %ymm0,  %ymm0      # 4 accumulators for the 16-wide loop
    vxorpd  %ymm1,  %ymm1,  %ymm1
    vxorpd  %ymm2,  %ymm2,  %ymm2
    vxorpd  %ymm3,  %ymm3,  %ymm3
    vxorpd  %ymm12, %ymm12, %ymm12     # accumulator for the 4-wide tail
    vxorpd  %ymm13, %ymm13, %ymm13     # accumulator for the 2-wide tail
    vxorpd  %ymm14, %ymm14, %ymm14     # accumulator for the 1-wide tail

    movq    %r8,  %rdx                 # pA = &A[i][k]
    movq    %r10, %rbx                 # pB = &A[j][k]
    movq    %rsi, %rax                 # k counter = m
    cmpq    $16, %rax
    jb      .Ltail4

.Lk16:
    vmovupd 0(%rdx),  %ymm4
    vmovupd 32(%rdx), %ymm5
    vmovupd 64(%rdx), %ymm6
    vmovupd 96(%rdx), %ymm7
    vmovupd 0(%rbx),  %ymm8
    vmovupd 32(%rbx), %ymm9
    vmovupd 64(%rbx), %ymm10
    vmovupd 96(%rbx), %ymm11
    vmulpd  %ymm8,  %ymm4, %ymm4
    vaddpd  %ymm4,  %ymm0, %ymm0
    vmulpd  %ymm9,  %ymm5, %ymm5
    vaddpd  %ymm5,  %ymm1, %ymm1
    vmulpd  %ymm10, %ymm6, %ymm6
    vaddpd  %ymm6,  %ymm2, %ymm2
    vmulpd  %ymm11, %ymm7, %ymm7
    vaddpd  %ymm7,  %ymm3, %ymm3
    addq    $128, %rdx
    addq    $128, %rbx
    subq    $16, %rax
    cmpq    $16, %rax
    jae     .Lk16

.Ltail4:
    cmpq    $4, %rax
    jb      .Ltail2
.Lk4:
    vmovupd 0(%rdx), %ymm4
    vmovupd 0(%rbx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm12, %ymm12
    addq    $32, %rdx
    addq    $32, %rbx
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Lk4

.Ltail2:
    cmpq    $2, %rax
    jb      .Ltail1
    vmovupd 0(%rdx), %xmm4
    vmovupd 0(%rbx), %xmm5
    vmulpd  %xmm5, %xmm4, %xmm4
    vaddpd  %xmm4, %xmm13, %xmm13
    addq    $16, %rdx
    addq    $16, %rbx
    subq    $2, %rax

.Ltail1:
    testq   %rax, %rax
    jz      .Lreduce
    vmovsd  0(%rdx), %xmm4
    vmovsd  0(%rbx), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm14, %xmm14

.Lreduce:
    vaddpd  %ymm1,  %ymm0,  %ymm0      # lanes 0-7
    vaddpd  %ymm3,  %ymm2,  %ymm2      # lanes 8-15
    vaddpd  %ymm2,  %ymm0,  %ymm0      # all 16 main lanes accumulated
    vaddpd  %ymm12, %ymm0,  %ymm0      # 4-wide tail (upper lanes are zero)
    vaddpd  %ymm13, %ymm0,  %ymm0      # 2-wide tail (upper lanes are zero)
    vaddpd  %ymm14, %ymm0,  %ymm0      # 1-wide tail (upper lanes are zero)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0        # dot product in xmm0[63:0]

    vmovsd  (%r11), %xmm1
    vmulsd  8(%rsp), %xmm1, %xmm1      # beta * C[i][j]
    vmulsd  0(%rsp), %xmm0, %xmm0      # alpha * dot
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)              # C[i][j] = beta*C[i][j] + alpha*dot

    addq    $8,  %r11                  # next column of C
    addq    %r12, %r10                 # next row of A
    addq    $1,  %r15                  # j++
    cmpq    %r14, %r15
    jle     .Lcol

    addq    %r13, %r9                  # next row of C
    addq    %r12, %r8                  # next row of A
    addq    $1,  %r14                  # i++
    cmpq    %rdi, %r14
    jl      .Lrow

.Ldone:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
