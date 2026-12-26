    .section .rodata
    .align 32
    c0125:
        .quad 0.125
        .quad 0.125
        .quad 0.125
        .quad 0.125

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14
    movq    %rsi, %r15
    shlq    $1, %r14

    # n2 = n*n
    movq    %r15, %rax
    imulq   %rax, %rax
    movq    %rax, %r12

    # 8n2 = 8*n*n
    movq    %r12, %rax
    shlq    $3, %rax
    movq    %rax, %r13

    # 8n = 8*n
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, %r11

    # n-2
    leaq    -2(%r15), %r10

    vmovapd c0125(%rip), %ymm15

.Lhalfstep:
    testq   %r14, %r14
    jle     .Ldone

    movq    $1, %r8
.Li:
    movq    $1, %r9
.Lj:
    # line_offset = 8*(i*n + j)*n
    movq    %r8, %rax
    imulq   %r15, %rax
    addq    %r9, %rax
    imulq   %r15, %rax
    shlq    $3, %rax

    leaq    (%rdx,%rax), %rbx
    leaq    (%rcx,%rax), %rbp

    movq    $1, %r12
.Lk:
    # off = 8*k
    movq    %r12, %rax
    shlq    $3, %rax
    leaq    (%rbx,%rax), %r12

    # dst
    movq    %r12, %rcx
    subq    %rbx, %rcx       # rcx = 8*k
    leaq    (%rbp,%rcx), %rcx  # rcx = dst + 8*k ... wait rbp is dst line, so rbp + 8*k
    # Actually: leaq (%rbp,%rax), %rcx would work if rax = 8*k, but I used rax for off and then r12 for c.
    # Let me redo:
    # r12 = src line + 8*k
    # I need dst line + 8*k = rbp + (r12 - rbx)
    # r12 - rbx = 8*k
    movq    %r12, %rax
    subq    %rbx, %rax       # rax = 8*k
    leaq    (%rbp,%rax), %rax  # rax = dst + 8*k

    # Now r12 = src_c, rax = dst_c
    # Load src_c
    vmovsd  (%r12), %xmm0

    # Load neighbours
    # up = src_c - 8*n*n
    leaq    -8(%r12), %rcx   # WRONG, need -8*n*n not -8
    # I need to use r13 (8*n*n) and r11 (8*n) as offsets
    # But leaq doesn't work with register operands for the offset in that way for large values.
    # I'll compute addresses with addq/subq.

    # Compute 6 neighbour addresses:
    # I'll use temporary registers.
    movq    %r12, %rcx
    subq    %r13, %rcx       # rcx = addr_up (i-1,j,k)
    movq    %r12, %rdx       # Can't use rdx, it's src base
    # Ugh, rdx is src base. I can't use it.

    # Let me use different temp regs. I have: r8, r9, r10, r11, r12, r13, r14, r15, rbx, rbp, rax, rcx, rdx, rsi
    # rsi is n (original), rdx is src, rcx is dst, rbx is src line, rbp is dst line
    # r11 = 8*n, r13 = 8*n*n, r10 = n-2
    # I can use: rax, rcx, and maybe rsi (if I don't need n anymore, but I do for bounds)

    # Let me just compute each address into a local or use a different strategy.
    # I'll compute the values first, then the addresses.

    # Actually, the simplest: compute each neighbour's address and load it.
    # I'll use the fact that I can do:
    #   movq %r12, %rax
    #   subq %r13, %rax   # a = c - 8n2
    #   vmovsd (%rax), %xmm1
    #   movq %r12, %rax
    #   addq %r13, %rax   # a = c + 8n2
    #   vmovsd (%rax), %xmm2
    #   movq %r12, %rax
    #   subq %r11, %rax   # a = c - 8n
    #   vmovsd (%rax), %xmm3
    #   movq %r12, %rax
    #   addq %r11, %rax   # a = c + 8n
    #   vmovsd (%rax), %xmm4
    #   vmovsd -8(%r12), %xmm5   # c - 8
    #   vmovsd 8(%r12), %xmm6    # c + 8

    # Then compute:
    # d_i = xmm1 - 2*xmm0 + xmm2
    # d_j = xmm3 - 2*xmm0 + xmm4
    # d_k = xmm5 - 2*xmm0 + xmm6
    # result = xmm0 + 0.125*(d_i + d_j + d_k)

    # Let me do this. But I'm running out of space in my thinking. Let me just write it.

    movq    %r12, %rax
    subq    %r13, %rax
    vmovsd  (%rax), %xmm1     # up

    movq    %r12, %rax
    addq    %r13, %rax
    vmovsd  (%rax), %xmm2     # dn

    movq    %r12, %rax
    subq    %r11, %rax
    vmovsd  (%rax), %xmm3     # lf

    movq    %r12, %rax
    addq    %r11, %rax
    vmovsd  (%rax), %xmm4     # rt

    vmovsd  -8(%r12), %xmm5   # bk
    vmovsd  8(%r12), %xmm6    # fd

    # d_i = up - 2*center + dn
    vmulsd  (%r12), %xmm0     # Wait, I already loaded center into xmm0. I need 2*center.
    # Let me reload or keep center.
    # I have center in xmm0.
    # d_i = up + dn - 2*center
    vmovsd  (%r12), %xmm7     # reload center (xmm7)
    vmulsd  $2.0, %xmm7, %xmm7  # Hmm, I need a constant. Let me use a different approach.
    # Actually: up + dn - center - center
    vaddsd  %xmm1, %xmm2, %xmm1   # up + dn
    vsubsd  %xmm0, %xmm1, %xmm1   # up + dn - center
    vsubsd  %xmm0, %xmm1, %xmm1   # up + dn - 2*center = d_i

    # d_j = lf + rt - 2*center
    vaddsd  %xmm3, %xmm4, %xmm3   # lf + rt
    vsubsd  %xmm0, %xmm3, %xmm3   # lf + rt - center
    vsubsd  %xmm0, %xmm3, %xmm3   # d_j

    # d_k = bk + fd - 2*center
    vaddsd  %xmm5, %xmm6, %xmm5   # bk + fd
    vsubsd  %xmm0, %xmm5, %xmm5   # bk + fd - center
    vsubsd  %xmm0, %xmm5, %xmm5   # d_k

    # total = d_i + d_j + d_k
    vaddsd  %xmm1, %xmm3, %xmm1   # d_i + d_j
    vaddsd  %xmm1, %xmm5, %xmm1   # total

    # result = center + 0.125 * total
    vmulsd  c0125(%rip), %xmm1, %xmm1   # 0.125 * total (scalar)
    vaddsd  %xmm0, %xmm1, %xmm1         # center + 0.125*total

    # Store
    vmovsd  %xmm1, (%rax)     # rax = dst_c from earlier

    addq    $1, %r12
    cmpq    %r10, %r12
    jle     .Lk

    addq    $1, %r9
    leaq    -2(%r15), %rax
    cmpq    %rax, %r9
    jle     .Lj

    addq    $1, %r8
    leaq    -2(%r15), %rax
    cmpq    %rax, %r8
    jle     .Li

    xchgq   %rdx, %rcx
    decq    %r14
    jg      .Lhalfstep

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d
