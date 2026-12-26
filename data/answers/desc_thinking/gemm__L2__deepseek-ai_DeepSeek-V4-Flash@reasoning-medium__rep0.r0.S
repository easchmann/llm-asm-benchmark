.text
.globl gemm
gemm:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %r15          # C
    movq %r8,  %rbp          # A
    movq %r9,  %rbx          # B

    vmovapd %xmm0, %xmm3     # keep alpha in xmm3
    vbroadcastsd %xmm1, %ymm12   # beta broadcast

    xorl %r10d, %r10d        # i = 0

.Li_loop:
    cmpq %r12, %r10
    jge .Ldone

    # C_row = C + i*nj
    movq %r10, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %r8

    # A_row = A + i*nk
    movq %r10, %rax
    imulq %r14, %rax
    leaq (%rbp,%rax,8), %r9

    xorl %ecx, %ecx          # j = 0

.Ljvec:
    # vectorized chunks of 4 columns
    movq %r13, %rax
    subq %rcx, %rax
    cmpq $4, %rax
    jl .Ljtail

    vmovupd (%r8,%rcx,8), %ymm15
    vmulpd %ymm12, %ymm15, %ymm15   # acc = beta * C

    xorl %r11d, %r11d        # k = 0
    movq %rcx, %rax          # B column offset = j

.Lkvec:
    vmovsd (%r9,%r11,8), %xmm0
    vmulsd %xmm3, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm14

    vmovupd (%rbx,%rax,8), %ymm2
    vmulpd %ymm14, %ymm2, %ymm2
    vaddpd %ymm2, %ymm15, %ymm15

    addq %r13, %rax
    incq %r11
    cmpq %r14, %r11
    jl .Lkvec

    vmovupd %ymm15, (%r8,%rcx,8)
    addq $4, %rcx
    jmp .Ljvec

.Ljtail:
    cmpq %r13, %rcx
    jge .Lnext_i

    vmovsd (%r8,%rcx,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4   # acc = beta * C

    xorl %r11d, %r11d
    movq %rcx, %rax

.Lktail:
    vmovsd (%r9,%r11,8), %xmm0
    vmulsd %xmm3, %xmm0, %xmm0

    vmovsd (%rbx,%rax,8), %xmm5
    vmulsd %xmm0, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4

    addq %r13, %rax
    incq %r11
    cmpq %r14, %r11
    jl .Lktail

    vmovsd %xmm4, (%r8,%rcx,8)
    incq %rcx
    jmp .Ljtail

.Lnext_i:
    incq %r10
    jmp .Li_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
