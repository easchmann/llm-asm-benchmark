.globl gemm
.type gemm, @function
gemm:
    pushq %rbx
    vzeroupper

    # Preserve alpha and beta in xmm6/xmm7 (callee-saved in SysV? No, only rbp/rbx/r12-r15; xmm6-xmm15 are callee-saved in MS, but not in SysV; we'll re-load when needed from stack if necessary.
    # Instead we'll store alpha/beta on stack for later, since they are overwritten.
    subq $16, %rsp
    vmovsd %xmm0, 0(%rsp)
    vmovsd %xmm1, 8(%rsp)

    # Compute nj & ~3 => nj & -4
    movq %rsi, %rbx
    andq $-4, %rbx          # rbx = nj & ~3

    # Loop over i = 0 .. ni-1
    movq %rdi, %rdi         # rdi = i (we'll use rdi for i counter)
    xorq %rdi, %rdi         # i = 0

.Lrow_loop:
    cmp %rdi, %rdi          # check if i >= ni? Actually not yet; compare with stored? We'll use a separate reg.
    # We'll keep a separate count register; use r12? avoid since not saved? We'll push r12 later? For simplicity, keep counter in rdi.
    # Better use another register. I'll use r12 for ni (callee-saved). So save and use r12.
    movq %rdi, %r12
    movq %rsi, %r13         # save nj
    movq %rdx, %r14         # save nk
    # Actually we already have them; but they get clobbered by loops. We'll store them.
    pushq %r12
    pushq %r13
    pushq %r14
    # Actually easier: store in callee-saved registers. We'll use r12=ni, r13=nj, r14=nk.
    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %r14

    # beta broadcast to ymm5
    vbroadcastsd 8(%rsp), %ymm5   # beta

.L_i_loop:
    testq %r12, %r12
    jz .L_done
    # Scale C row by beta:
    # vector part
    xorq %rax, %rax         # j=0
    movq %rbx, %rcx2        # use rcx? But rcx is C pointer; we'll use another reg. Use r11 as column counter.
    # We'll use r11 for j
    xorq %r11, %r11
.L_beta_vec:
    cmp %rbx, %r11
    jge .L_beta_scalar
    # load 4 doubles from C at rcx + 8*r11
    vmovupd (%rcx,%r11,8), %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r11,8)
    addq $4, %r11
    jmp .L_beta_vec
.L_beta_scalar:
    cmp %r13, %r11
    jge .L_beta_done
    vmovsd (%rcx,%r11,8), %xmm0
    vmulsd 8(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, (%rcx,%r11,8)
    incq %r11
    jmp .L_beta_scalar
.L_beta_done:

    # Now k loop
    xorq %r11, %r11         # k=0
    movq %r9, %r10          # r10 = B pointer (row 0)
.L_k_loop:
    cmp %r14, %r11
    jge .L_next_i
    # compute s = alpha * A[i][k]
    movq %r8, %rax          # A row pointer
    vmovsd 0(%rax,%r11,8), %xmm0
    vmulsd 0(%rsp), %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm2    # ymm2 = s broadcast

    # vector part
    xorq %rax, %rax         # j=0
.L_k_vec:
    cmp %rbx, %rax
    jge .L_k_scalar
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd (%rcx,%rax,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq $4, %rax
    jmp .L_k_vec
.L_k_scalar:
    cmp %r13, %rax
    jge .L_k_done
    vmovsd (%r10,%rax,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd (%rcx,%rax,8), %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%rcx,%rax,8)
    incq %rax
    jmp .L_k_scalar
.L_k_done:
    # advance B row by nj
    leaq (%r10,%r13,8), %r10
    incq %r11
    jmp .L_k_loop

.L_next_i:
    # advance C row, A row
    leaq (%rcx,%r13,8), %rcx
    leaq (%r8,%r14,8), %r8
    decq %r12
    jmp .L_i_loop

.L_done:
    vzeroupper
    addq $16, %rsp
    popq %rbx
    ret
.size gemm, .-gemm
