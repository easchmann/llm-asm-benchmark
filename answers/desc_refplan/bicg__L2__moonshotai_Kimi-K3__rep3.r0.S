    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    # args: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r at 8(%rsp)
    movq    8(%rsp), %r10           # r10 = r (7th argument)
    movq    %rdi, %r11
    andq    $-4, %r11               # r11 = m & ~3 (number of vector lanes' worth of columns)

    #---- clear s: s is undefined on entry, so zero it first ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax              # j = 0
.Lclr4:
    cmpq    %r11, %rax
    jge     .Lclr1
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lclr4
.Lclr1:
    cmpq    %rdi, %rax
    jge     .Lrow
    vmovsd  %xmm0, (%rcx,%rax,8)
    addq    $1, %rax
    jmp     .Lclr1

    #---- row loop: n iterations (n >= 1, so do-while) ----
.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2     # ymm2 = accumulator for q[i] = dot(A row, p)
    vbroadcastsd (%r10), %ymm3      # ymm3 = r[i] in all lanes
    xorl    %eax, %eax              # j = 0

.Lrow4:                             # vector part: 4 columns per iteration
    cmpq    %r11, %rax
    jge     .Lred
    vmovupd (%rdx,%rax,8), %ymm0    # A[i][j..j+3]
    vmovupd (%r9,%rax,8), %ymm1     # p[j..j+3]
    vmulpd  %ymm1, %ymm0, %ymm1     # A*p
    vaddpd  %ymm1, %ymm2, %ymm2     # accumulate q[i]
    vmovupd (%rcx,%rax,8), %ymm4    # s[j..j+3]
    vmulpd  %ymm3, %ymm0, %ymm0     # A*r[i]
    vaddpd  %ymm4, %ymm0, %ymm0     # s += A*r[i]
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lrow4

.Lred:                              # reduce ymm2 to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

.Lrow1:                             # scalar tail for j = (m&~3) .. m-1
    cmpq    %rdi, %rax
    jge     .Lq
    vmovsd  (%rdx,%rax,8), %xmm0    # A[i][j]
    vmulsd  (%r9,%rax,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2     # q[i] += A[i][j]*p[j]
    vmovsd  (%rdx,%rax,8), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0     # A[i][j]*r[i]  (low lane of ymm3 = r[i])
    vaddsd  (%rcx,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)    # s[j] += A[i][j]*r[i]
    addq    $1, %rax
    jmp     .Lrow1

.Lq:
    vmovsd  %xmm2, (%r8)            # q[i] = accumulated dot product
    leaq    (%rdx,%rdi,8), %rdx     # advance A to next row (8*m bytes)
    addq    $8, %r10                # advance r
    addq    $8, %r8                 # advance q
    subq    $1, %rsi                # one fewer row
    jne     .Lrow

    vzeroupper
    ret
    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
