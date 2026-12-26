# mm2: D = alpha*A*B*C + beta*D
#   A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj (scratch)
#   Row-major doubles. tmp holds alpha*A*B; D updated in place per row.
    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %r8, %rbx                 # tmp
    movq %r9, %rbp                 # A
    movq 56(%rsp), %r12            # B
    movq 64(%rsp), %r13            # C
    movq 72(%rsp), %r14            # D
    movq %rsi, %r15                # nj
    movq %rdx, %r9                 # nk
    movq %rcx, %r8                 # nl
    vbroadcastsd %xmm0, %ymm0      # ymm0 = alpha
    vbroadcastsd %xmm1, %ymm1      # ymm1 = beta

.Li_loop:
    # zero tmp row
    movq %r15, %rax
    movq %rbx, %r11
    vxorpd %ymm4, %ymm4, %ymm4
.Lz_loop:
    cmpq $4, %rax
    jb .Lz_tail
    vmovupd %ymm4, (%r11)
    addq $32, %r11
    subq $4, %rax
    jmp .Lz_loop
.Lz_tail:
    testq %rax, %rax
    jz .Lz_done
.Lz_st:
    vmovsd %xmm4, (%r11)
    addq $8, %r11
    decq %rax
    jnz .Lz_st
.Lz_done:

    # tmp row += sum_k A[i][k] * B[k][:]
    movq %r9, %rsi                 # k = nk
    movq %r12, %r10                # Brow = B
    movq %rbp, %rax                # Arow = A (scan)
.Lk_loop:
    vbroadcastsd (%rax), %ymm2     # broadcast A[i][k]
    movq %r15, %rcx
    movq %rbx, %r11
    movq %r10, %rdx
.Lkj_loop:
    cmpq $4, %rcx
    jb .Lkj_tail
    vmovupd (%rdx), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd (%r11), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11)
    addq $32, %rdx
    addq $32, %r11
    subq $4, %rcx
    jmp .Lkj_loop
.Lkj_tail:
    testq %rcx, %rcx
    jz .Lkj_done
.Lkj_st:
    vmovsd (%rdx), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vmovsd (%r11), %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%r11)
    addq $8, %rdx
    addq $8, %r11
    decq %rcx
    jnz .Lkj_st
.Lkj_done:
    addq $8, %rax
    leaq (%r10,%r15,8), %r10
    decq %rsi
    jnz .Lk_loop

    # tmp row *= alpha
    movq %r15, %rcx
    movq %rbx, %r11
.Las_loop:
    cmpq $4, %rcx
    jb .Las_tail
    vmovupd (%r11), %ymm4
    vmulpd %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%r11)
    addq $32, %r11
    subq $4, %rcx
    jmp .Las_loop
.Las_tail:
    testq %rcx, %rcx
    jz .Las_done
.Las_st:
    vmovsd (%r11), %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    vmovsd %xmm4, (%r11)
    addq $8, %r11
    decq %rcx
    jnz .Las_st
.Las_done:

    # D row *= beta
    movq %r8, %rcx
    movq %r14, %r11
.Lbs_loop:
    cmpq $4, %rcx
    jb .Lbs_tail
    vmovupd (%r11), %ymm4
    vmulpd %ymm1, %ymm4, %ymm4
    vmovupd %ymm4, (%r11)
    addq $32, %r11
    subq $4, %rcx
    jmp .Lbs_loop
.Lbs_tail:
    testq %rcx, %rcx
    jz .Lbs_done
.Lbs_st:
    vmovsd (%r11), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%r11)
    addq $8, %r11
    decq %rcx
    jnz .Lbs_st
.Lbs_done:

    # D row += sum_j tmp[i][j] * C[j][:]
    movq %r15, %rsi                # j = nj
    movq %rbx, %rax                # tmp row scan
    movq %r13, %r10                # Crow = C
.Lj_loop:
    vbroadcastsd (%rax), %ymm2     # broadcast tmp[i][j]
    movq %r8, %rcx
    movq %r14, %r11
    movq %r10, %rdx
.Ljl_loop:
    cmpq $4, %rcx
    jb .Ljl_tail
    vmovupd (%rdx), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd (%r11), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11)
    addq $32, %rdx
    addq $32, %r11
    subq $4, %rcx
    jmp .Ljl_loop
.Ljl_tail:
    testq %rcx, %rcx
    jz .Ljl_done
.Ljl_st:
    vmovsd (%rdx), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vmovsd (%r11), %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%r11)
    addq $8, %rdx
    addq $8, %r11
    decq %rcx
    jnz .Ljl_st
.Ljl_done:
    addq $8, %rax
    leaq (%r10,%r8,8), %r10        # Crow += nl
    decq %rsi
    jnz .Lj_loop

    # advance to next row
    leaq (%rbx,%r15,8), %rbx       # tmp row += nj
    leaq (%rbp,%r9,8), %rbp        # A row += nk
    leaq (%r14,%r8,8), %r14        # D row += nl
    decq %rdi
    jnz .Li_loop

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm2, .-mm2
