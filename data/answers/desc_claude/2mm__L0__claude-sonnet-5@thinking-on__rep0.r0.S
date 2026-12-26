    .text
    .globl mm2
    .type mm2,@function
mm2:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # stack args (after the 6 pushes): B at 56(%rsp), C at 64(%rsp), D at 72(%rsp)
    movq 56(%rsp), %r12      # B
    movq 64(%rsp), %r13      # C
    movq 72(%rsp), %rbp      # D

    movq %rdi, %r10          # ni
    movq %rsi, %r11          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %r15          # nl
    movq %r8,  %rbx          # tmp
    # %r9 already holds A

    vmovapd %xmm0, %xmm15        # alpha
    vmovapd %xmm1, %xmm14        # beta
    vbroadcastsd %xmm14, %ymm13  # beta broadcast (xmm13 low lane == beta too)

    # ---------- Loop nest 1: tmp = alpha * A * B ----------
    xorq %rax, %rax              # i = 0
.Lnest1_outer:
    cmpq %r10, %rax
    jge .Lnest1_outer_end

    # rdi = tmp + i*nj*8
    movq %rax, %rdi
    imulq %r11, %rdi
    leaq (%rbx,%rdi,8), %rdi

    # zero tmp row
    vxorpd %ymm0, %ymm0, %ymm0
    movq %r11, %rdx
    andq $-4, %rdx
    xorq %rsi, %rsi
.Lz_vec:
    cmpq %rdx, %rsi
    jge .Lz_tail
    vmovupd %ymm0, (%rdi,%rsi,8)
    addq $4, %rsi
    jmp .Lz_vec
.Lz_tail:
    cmpq %r11, %rsi
    jge .Lz_done
    vmovsd %xmm0, (%rdi,%rsi,8)
    incq %rsi
    jmp .Lz_tail
.Lz_done:

    xorq %r8, %r8             # k = 0
.Lnest1_k:
    cmpq %r14, %r8
    jge .Lnest1_k_end

    movq %rax, %rdx
    imulq %r14, %rdx
    addq %r8, %rdx
    vmovsd (%r9,%rdx,8), %xmm1
    vmulsd %xmm15, %xmm1, %xmm1
    vbroadcastsd %xmm1, %ymm1

    movq %r8, %rcx
    imulq %r11, %rcx
    leaq (%r12,%rcx,8), %rcx

    movq %r11, %rdx
    andq $-4, %rdx
    xorq %rsi, %rsi
.Lnest1_j_vec:
    cmpq %rdx, %rsi
    jge .Lnest1_j_tail
    vmovupd (%rdi,%rsi,8), %ymm2
    vmovupd (%rcx,%rsi,8), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3
    vaddpd %ymm2, %ymm3, %ymm2
    vmovupd %ymm2, (%rdi,%rsi,8)
    addq $4, %rsi
    jmp .Lnest1_j_vec
.Lnest1_j_tail:
    cmpq %r11, %rsi
    jge .Lnest1_j_done
    vmovsd (%rdi,%rsi,8), %xmm2
    vmovsd (%rcx,%rsi,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm2, %xmm3, %xmm2
    vmovsd %xmm2, (%rdi,%rsi,8)
    incq %rsi
    jmp .Lnest1_j_tail
.Lnest1_j_done:

    incq %r8
    jmp .Lnest1_k
.Lnest1_k_end:

    incq %rax
    jmp .Lnest1_outer
.Lnest1_outer_end:

    # ---------- Loop nest 2: D = beta*D + tmp * C ----------
    xorq %rax, %rax              # i = 0
.Lnest2_outer:
    cmpq %r10, %rax
    jge .Lnest2_outer_end

    # rdi = D + i*nl*8
    movq %rax, %rdi
    imulq %r15, %rdi
    leaq (%rbp,%rdi,8), %rdi

    # D row *= beta
    movq %r15, %rdx
    andq $-4, %rdx
    xorq %rsi, %rsi
.Lb_vec:
    cmpq %rdx, %rsi
    jge .Lb_tail
    vmovupd (%rdi,%rsi,8), %ymm2
    vmulpd %ymm13, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rsi,8)
    addq $4, %rsi
    jmp .Lb_vec
.Lb_tail:
    cmpq %r15, %rsi
    jge .Lb_done
    vmovsd (%rdi,%rsi,8), %xmm2
    vmulsd %xmm13, %xmm2, %xmm2
    vmovsd %xmm2, (%rdi,%rsi,8)
    incq %rsi
    jmp .Lb_tail
.Lb_done:

    xorq %r8, %r8             # k = 0
.Lnest2_k:
    cmpq %r11, %r8
    jge .Lnest2_k_end

    movq %rax, %rdx
    imulq %r11, %rdx
    addq %r8, %rdx
    vmovsd (%rbx,%rdx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    movq %r8, %rcx
    imulq %r15, %rcx
    leaq (%r13,%rcx,8), %rcx

    movq %r15, %rdx
    andq $-4, %rdx
    xorq %rsi, %rsi
.Lnest2_j_vec:
    cmpq %rdx, %rsi
    jge .Lnest2_j_tail
    vmovupd (%rdi,%rsi,8), %ymm2
    vmovupd (%rcx,%rsi,8), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3
    vaddpd %ymm2, %ymm3, %ymm2
    vmovupd %ymm2, (%rdi,%rsi,8)
    addq $4, %rsi
    jmp .Lnest2_j_vec
.Lnest2_j_tail:
    cmpq %r15, %rsi
    jge .Lnest2_j_done
    vmovsd (%rdi,%rsi,8), %xmm2
    vmovsd (%rcx,%rsi,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm2, %xmm3, %xmm2
    vmovsd %xmm2, (%rdi,%rsi,8)
    incq %rsi
    jmp .Lnest2_j_tail
.Lnest2_j_done:

    incq %r8
    jmp .Lnest2_k
.Lnest2_k_end:

    incq %rax
    jmp .Lnest2_outer
.Lnest2_outer_end:

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size mm2, .-mm2
