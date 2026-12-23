    .text
.globl mm2
.type mm2, @function
mm2:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %r15          # nl
    vmovsd %xmm0, %xmm12     # alpha
    vmovsd %xmm1, %xmm13     # beta

    movq %r8, %rbx           # tmp
    movq %r9, %rbp           # A
    movq 56(%rsp), %r8       # B (after 6 pushes)

    # ---- tmp = alpha * A * B ----
    xorq %r10, %r10          # i = 0
.L1_i:
    cmpq %r12, %r10
    jae .L1_end

    # tmp_row = tmp + i*nj
    movq %r10, %rax
    imulq %r13, %rax
    leaq (%rbx,%rax,8), %r11

    # zero tmp row
    xorl %ecx, %ecx
    vxorpd %ymm14, %ymm14, %ymm14
    movq %r13, %rax
    shrq $2, %rax
    testq %rax, %rax
    jz .L1_zero_scalar_pre
.L1_zero_vec:
    vmovupd %ymm14, (%r11,%rcx,8)
    addq $4, %rcx
    decq %rax
    jnz .L1_zero_vec
.L1_zero_scalar_pre:
    movq %r13, %rax
    andq $3, %rax
    testq %rax, %rax
    jz .L1_zero_done
.L1_zero_scalar:
    vmovsd %xmm14, (%r11,%rcx,8)
    incq %rcx
    decq %rax
    jnz .L1_zero_scalar
.L1_zero_done:

    # A_row = A + i*nk
    movq %r10, %rax
    imulq %r14, %rax
    leaq (%rbp,%rax,8), %rsi

    xorl %ecx, %ecx          # k = 0
.L1_k:
    cmpq %r14, %rcx
    jae .L1_next_i

    # scalar = alpha * A[i*nk + k]
    vmovsd (%rsi,%rcx,8), %xmm0
    vmulsd %xmm12, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm15

    # B_row = B + k*nj
    movq %rcx, %rax
    imulq %r13, %rax
    leaq (%r8,%rax,8), %rdx

    # vector tail over j
    xorl %edi, %edi
    movq %r13, %rax
    shrq $2, %rax
    testq %rax, %rax
    jz .L1_vec_tail_pre
.L1_vec:
    vmovupd (%rdx,%rdi,8), %ymm0
    vmovupd (%r11,%rdi,8), %ymm1
    vmulpd %ymm15, %ymm0, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%rdi,8)
    addq $4, %rdi
    decq %rax
    jnz .L1_vec
.L1_vec_tail_pre:
    movq %r13, %rax
    andq $3, %rax
    testq %rax, %rax
    jz .L1_k_next
.L1_scalar:
    vmovsd (%rdx,%rdi,8), %xmm0
    vmovsd (%r11,%rdi,8), %xmm1
    vmulsd %xmm15, %xmm0, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r11,%rdi,8)
    incq %rdi
    decq %rax
    jnz .L1_scalar
.L1_k_next:
    incq %rcx
    jmp .L1_k

.L1_next_i:
    incq %r10
    jmp .L1_i
.L1_end:

    # ---- D = beta * D + tmp * C ----
    movq 64(%rsp), %r9       # C
    movq 72(%rsp), %r8       # D

    xorq %r10, %r10          # i = 0
.L2_i:
    cmpq %r12, %r10
    jae .L2_end

    # D_row = D + i*nl
    movq %r10, %rax
    imulq %r15, %rax
    leaq (%r8,%rax,8), %r11

    # tmp_row = tmp + i*nj
    movq %r10, %rax
    imulq %r13, %rax
    leaq (%rbx,%rax,8), %rsi

    # scale D_row by beta
    xorl %ecx, %ecx
    vbroadcastsd %xmm13, %ymm14
    movq %r15, %rax
    shrq $2, %rax
    testq %rax, %rax
    jz .L2_scale_scalar_pre
.L2_scale_vec:
    vmovupd (%r11,%rcx,8), %ymm0
    vmulpd %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rcx,8)
    addq $4, %rcx
    decq %rax
    jnz .L2_scale_vec
.L2_scale_scalar_pre:
    movq %r15, %rax
    andq $3, %rax
    testq %rax, %rax
    jz .L2_scale_done
.L2_scale_scalar:
    vmovsd (%r11,%rcx,8), %xmm0
    vmulsd %xmm13, %xmm0, %xmm0
    vmovsd %xmm0, (%r11,%rcx,8)
    incq %rcx
    decq %rax
    jnz .L2_scale_scalar
.L2_scale_done:

    xorl %ecx, %ecx          # k = 0
.L2_k:
    cmpq %r13, %rcx
    jae .L2_next_i

    vmovsd (%rsi,%rcx,8), %xmm0
    vbroadcastsd %xmm0, %ymm15

    # C_row = C + k*nl
    movq %rcx, %rax
    imulq %r15, %rax
    leaq (%r9,%rax,8), %rdx

    xorl %edi, %edi
    movq %r15, %rax
    shrq $2, %rax
    testq %rax, %rax
    jz .L2_vec_tail_pre
.L2_vec:
    vmovupd (%rdx,%rdi,8), %ymm0
    vmovupd (%r11,%rdi,8), %ymm1
    vmulpd %ymm15, %ymm0, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%rdi,8)
    addq $4, %rdi
    decq %rax
    jnz .L2_vec
.L2_vec_tail_pre:
    movq %r15, %rax
    andq $3, %rax
    testq %rax, %rax
    jz .L2_k_next
.L2_scalar:
    vmovsd (%rdx,%rdi,8), %xmm0
    vmovsd (%r11,%rdi,8), %xmm1
    vmulsd %xmm15, %xmm0, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r11,%rdi,8)
    incq %rdi
    decq %rax
    jnz .L2_scalar
.L2_k_next:
    incq %rcx
    jmp .L2_k

.L2_next_i:
    incq %r10
    jmp .L2_i
.L2_end:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .note.GNU-stack,"",@progbits
