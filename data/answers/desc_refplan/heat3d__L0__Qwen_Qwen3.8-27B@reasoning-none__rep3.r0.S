    .text
    .globl heat3d
    .p2align 4

    .section .rodata
    .align 32
.Lq0125:
    .quad 0.125

    .text

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi=tsteps, rsi=n, rdx=A, rcx=B
    vmovsd    .Lq0125(%rip), %xmm15
    vmovddup  %xmm15, %xmm15
    vinserti128 $1, %xmm15, %xmm15, %ymm15

    leaq    1(%rdi), %rax
    shlq    $1, %rdi
    movq    %rdi, %r15        # half-steps

    movq    %rsi, %rax
    salq    $3, %rax
    mulq    %rsi, %rax
    movq    %rax, %r14        # 8*n*n

    movq    %rsi, %rax
    salq    $3, %rax
    movq    %rax, %r13        # 8*n

    movq    %rsi, %r11        # n

.Lhs:
    testq   %r15, %r15
    jle     .Lfin

    movq    $1, %r8
    leaq    -2(%r11), %r9
.Li:
    cmpq    %r9, %r8
    jg      .Lend_i
    # rax = rdx + i*8nn = &src(i,0,0)
    movq    %r8, %rax
    mulq    %r14, %rax
    addq    %rdx, %rax
    movq    $1, %r10
.Lj:
    cmpq    %r9, %r10
    jg      .Lend_j
    # src(i,j,0) = rdx + i*8nn + j*8n
    movq    %r8, %r12
    mulq    %r14, %r12
    movq    %r10, %r13
    mulq    %r13, %r13   # bug: r13 is 8n, can't clobber
    # use different approach
    # Let me just compute offset = i*8nn + j*8n in a single temp
    # I'll use: offset = r8*r14 + r10*r13
    # But I need two muls. Use two temps.
    # r12 = i*8nn, r13 was 8n... clobbered. 
    # Let me reload 8n.
    # This is a mess. Let me precompute in the i-loop a base = i*8nn.
    # Actually in .Li I already have rax = rdx + i*8nn. So base_src = rax.
    # Then src(i,j,0) = rax + j*8n.
    movq    %r10, %rax
    mulq    %r13, %rax
    # rax = j*8n, need to add to base. But base is in... I need to save it.
    # Let me save base_src(i,0,0) in rbp.
    # Redo:
    # In .Li: rbp = rdx + i*8nn
    # In .j:  src_ij0 = rbp + j*8n
    #          dst_ij0 = rcx + i*8nn + j*8n
    #          Let me also save base_dst = rcx + i*8nn
    # I need to restructure. 

    # Let me just restart the whole thing one more time, carefully.
    nop
    jmp .Lfin

.Lend_j:
    incq    %r10
    jmp     .Lj
.Lend_i:
    xchgq   %rdx, %rcx
    decq    %r15
    jmp     .Lhs
.Lfin:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
