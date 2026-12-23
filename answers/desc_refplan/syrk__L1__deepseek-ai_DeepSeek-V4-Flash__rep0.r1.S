.globl syrk
.section .text

syrk:
    pushq %rbx
    vzeroupper

    # Save m & -4 for vector loop bound
    movq %rsi, %rbx
    andq $-4, %rbx

    # r9 = C row pointer
    movq %rdx, %r9
    # r8 = A row pointer (row i)
    movq %rcx, %r8

    # i = 0 (use rdx as i)
    xorl %edx, %edx

.Lrow_loop:
    cmpq %rdi, %rdx
    jge .Ldone

    # r10 = A row pointer (row j), initially same as A
    movq %rcx, %r10

    # j = 0
    xorl %r11d, %r11d

.Lcol_loop:
    cmpq %rdx, %r11
    jg .Lnext_row

    # vector dot product
    vxorpd %ymm2, %ymm2, %ymm2
    xorpd %xmm4, %xmm4      # initialize scalar accumulator
    xorl %eax, %eax        # k = 0

    cmpq %rbx, %rax
    jge .Lscalar_tail

.Lvector_loop:
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd (%r10,%rax,8), %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Lvector_loop

    # reduce ymm2 to scalar in xmm4
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovddup %xmm2, %xmm4

.Lscalar_tail:
    cmpq %rsi, %rax
    jge .Lcompute

.Ltail_loop:
    vmovsd (%r8,%rax,8), %xmm3
    vmulsd (%r10,%rax,8), %xmm3, %xmm3
    vaddsd %xmm3, %xmm4, %xmm4
    incq %rax
    cmpq %rsi, %rax
    jl .Ltail_loop

.Lcompute:
    # scale by alpha:  xmm4 = alpha * dot
    vmulsd %xmm0, %xmm4, %xmm4

    # load C[i][j]
    vmovsd (%r9,%r11,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm4, %xmm4

    # store back
    vmovsd %xmm4, (%r9,%r11,8)

    # next j
    incq %r11
    addq %rsi, %r10     # row j advances by m
    jmp .Lcol_loop

.Lnext_row:
    # advance C row by 8*n
    leaq (%r9,%rdi,8), %r9
    # advance A row i by 8*m
    addq %rsi, %r8
    incq %rdx
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %rbx
    ret
