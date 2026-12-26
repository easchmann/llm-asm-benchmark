    .text
    .globl  spark_flattening
    .type   spark_flattening, @function
spark_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    # constants
    movsd   .LC085(%rip), %xmm8        # 0.85
    movapd  %xmm8, %xmm9
    subsd   .LC075(%rip), %xmm9        # 0.85 - 0.75
    movsd   .LC1(%rip), %xmm10         # 1.0
    movsd   .LC075(%rip), %xmm11       # 0.75
    movsd   .LC075(%rip), %xmm12
    subsd   .LC025(%rip), %xmm12       # 0.75 - 0.25
    movsd   .LCtiny(%rip), %xmm13      # 1e-99
    pcmpeqd %xmm14, %xmm14
    psrlq   $1, %xmm14                 # abs mask
    xorpd   %xmm15, %xmm15             # 0.0

    leaq    168(%rsi), %rax            # cell 0 (3*56 bytes)
    xorl    %r9d, %r9d                 # i = 0
.Louter:
    leaq    -56(%rax), %rcx            # cell i-1
    movl    $3, %r8d
    movapd  %xmm10, %xmm7              # m = 1.0
.Linner:
    # ad = |P(ii+1) - P(ii-1)|
    movsd   88(%rcx), %xmm0
    subsd   -24(%rcx), %xmm0
    andpd   %xmm14, %xmm0
    # ad2 = |P(ii+2) - P(ii-2)|, max with 1e-99
    movsd   144(%rcx), %xmm1
    subsd   -80(%rcx), %xmm1
    andpd   %xmm14, %xmm1
    maxsd   %xmm13, %xmm1              # ad2 > 1e-99 ? ad2 : 1e-99
    # beta
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    # z = ad / (gamma * p)
    movsd   40(%rcx), %xmm3
    mulsd   32(%rcx), %xmm3
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4
    # f = clamp((0.85 - beta) / (0.85-0.75), 0, 1)
    movapd  %xmm8, %xmm5
    subsd   %xmm2, %xmm5
    divsd   %xmm9, %xmm5
    minsd   %xmm10, %xmm5              # f < 1 ? f : 1
    maxsd   %xmm15, %xmm5              # f > 0 ? f : 0
    # fz = min((0.75 - z) / 0.5, 1)
    movapd  %xmm11, %xmm6
    subsd   %xmm4, %xmm6
    divsd   %xmm12, %xmm6
    minsd   %xmm10, %xmm6
    maxsd   %xmm6, %xmm5               # f = f > fz ? f : fz
    # mask = vx(ii+1) < vx(ii-1)
    movsd   64(%rcx), %xmm1
    cmpltsd -48(%rcx), %xmm1
    andpd   %xmm1, %xmm5
    andnpd  %xmm10, %xmm1              # ~mask & 1.0
    orpd    %xmm1, %xmm5               # f = mask ? f : 1.0
    # m = m < f ? m : f
    minsd   %xmm5, %xmm7

    addq    $56, %rcx
    decl    %r8d
    jnz     .Linner

    movsd   %xmm7, (%rdx,%r9,8)
    addq    $56, %rax
    incq    %r9
    cmpq    %rdi, %r9
    jl      .Louter
.Ldone:
    ret
    .size   spark_flattening, .-spark_flattening

    .section .rodata
    .align  8
.LC085:  .double 0.85
.LC075:  .double 0.75
.LC025:  .double 0.25
.LC1:    .double 1.0
.LCtiny: .double 1e-99
    .section .note.GNU-stack,"",@progbits
