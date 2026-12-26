    .text
    .globl bicg
    .type bicg, @function

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rbp), %r10   # r10 = r

    movq    %rdi, %r13       # r13 = m
    movq    %rsi, %r14       # r14 = n
    movq    %rdx, %r12       # r12 = A
    movq    %rcx, %rbx       # rbx = s
    movq    %r8,  %r15       # r15 = q
    # r9 = p

    # Zero s
    movq    %r13, %rax
    shrq    $2, %rax
    vzeroupper
    vxorpd  %ymm0, %ymm0, %ymm0
    testq   %rax, %rax
    je      .Lzero_v_done
    movq    %rbx, %rcx
    .Lzero_v:
        vmovapd %ymm0, (%rcx)
        addq    $32, %rcx
        decq    %rax
        jne     .Lzero_v
    .Lzero_v_done:

    movq    %r13, %rax
    andq    $3, %rax
    testq   %rax, %rax
    je      .Lzero_t_done
    # offset = (m & ~3) * 8
    movq    %r13, %r14
    andq    $-4, %r14
    salq    $3, %r14
    leaq    (%rbx, %r14), %rcx
    .Lzero_t:
        movsd   $0.0, (%rcx)
        addq    $8, %rcx
        decq    %rax
        jne     .Lzero_t
    .Lzero_t_done:

    xorq    %rax, %rax       # i = 0
    .Louter:
        cmpq    %r14, %rax
        jge     .Louter_done

        # r[i] broadcast
        leaq    (%r10, %rax, 8), %rcx
        movsd   (%rcx), %xmm0
        vbroadcastsd %xmm0, %ymm0

        vzeroupper
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %xmm5, %xmm5, %xmm5

        # A row pointer = A + i*m*8
        movq    %r13, %r14
        imulq   %rax, %r14
        salq    $3, %r14
        leaq    (%r12, %r14), %rsi   # rsi = A row

        movq    %r9,  %rcx           # rcx = p
        movq    %rbx, %r14           # r14 = s

        movq    %r13, %rax
        shrq    $2, %rax             # m/4

        testq   %rax, %rax
        jle     .Lvec_done
        .Lvec:
            vmovapd (%rsi), %ymm2
            vmovapd (%rcx), %ymm3
            vmulpd  %ymm3, %ymm2, %ymm2
            vaddpd  %ymm2, %ymm1, %ymm1
            vmulpd  %ymm0, %ymm2, %ymm2
            vmovapd (%r14), %ymm4
            vaddpd  %ymm2, %ymm4, %ymm4
            vmovapd %ymm4, (%r14)
            addq    $32, %rsi
            addq    $32, %rcx
            addq    $32, %r14
            decq    %rax
            jne     .Lvec
        .Lvec_done:

        movq    %r13, %rax
        andq    $3, %rax
        testq   %rax, %rax
        jle     .Ltail_done
        .Ltail:
            movsd   (%rsi), %xmm2
            movsd   (%rcx), %xmm3
            mulsd   %xmm3, %xmm2
            addsd   %xmm2, %xmm5
            mulsd   %xmm0, %xmm2
            movsd   (%r14), %xmm4
            addsd   %xmm2, %xmm4
            movsd   %xmm4, (%r14)
            addq    $8, %rsi
            addq    $8, %rcx
            addq    $8, %r14
            decq    %rax
            jne     .Ltail
        .Ltail_done:

        vextractf128 $1, %ymm1, %xmm6
        vaddpd       %xmm6, %xmm1, %xmm1
        movhlps      %xmm1, %xmm6
        addsd        %xmm6, %xmm1
        addsd        %xmm5, %xmm1

        leaq    (%r15, %rax, 8), %rcx
        movsd   %xmm1, (%rcx)

        incq    %rax
        jmp     .Louter
    .Louter_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size bicg, .-bicg
