.text
.globl mm2
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save sizes in callee-saved registers
    movq %rdi, %rbx       # ni
    movq %rsi, %rbp       # nj
    movq %rdx, %r12       # nk
    movq %rcx, %r13       # nl

    # Save pointers in callee-saved registers
    movq %r8, %r14        # tmp
    movq %r9, %r15        # A

    # Load B, C, D from stack offsets (after pushes: 48 bytes pushed)
    movq 56(%rsp), %r8    # B
    movq 64(%rsp), %r9    # C
    movq 72(%rsp), %r10   # D

    # Phase 1: tmp = alpha * A * B
    xorq %r11, %r11       # i = 0

.Lp1_i:
    cmpq %rbx, %r11
    jge .Lp1_done

    # Compute row pointers
    movq %r14, %rax       # tmp
    movq %r11, %rcx
    imulq %rbp, %rcx
    leaq (%rax,%rcx,8), %rsi   # tmp row

    movq %r15, %rax       # A
    movq %r11, %rcx
    imulq %r12, %rcx
    leaq (%rax,%rcx,8), %rdi   # A row

    # Zero tmp row: vector part
    xorq %rax, %rax
    movq %rbp, %rcx
    andq $-4, %rcx
    vxorps %ymm0, %ymm0, %ymm0
.Lp1_zero_vec:
    testq %rcx, %rcx
    jz .Lp1_zero_scalar
    vmovupd %ymm0, (%rsi,%rax,8)
    addq $4, %rax
    subq $4, %rcx
    jmp .Lp1_zero_vec
.Lp1_zero_scalar:
    cmpq %rbp, %rax
    jge .Lp1_zero_done
    vmovsd %xmm0, (%rsi,%rax,8)
    incq %rax
    jmp .Lp1_zero_scalar
.Lp1_zero_done:

    # k loop
    xorq %rcx, %rcx       # k = 0
.Lp1_k:
    cmpq %r12, %rcx
    jge .Lp1_k_done

    # s = alpha * A[i][k]
    vmovsd (%rdi,%rcx,8), %xmm2
    vmulpd %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # B row pointer
    movq %rcx, %rdx
    imulq %rbp, %rdx
    leaq (%r8,%rdx,8), %rdx

    # j loop vector part
    xorq %rax, %rax
    movq %rbp, %r9
    andq $-4, %r9
.Lp1_j_vec:
    testq %r9, %r9
    jz .Lp1_j_scalar
    vmovupd (%rdx,%rax,8), %ymm4
    vmovupd (%rsi,%rax,8), %ymm5
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rsi,%rax,8)
    addq $4, %rax
    subq $4, %r9
    jmp .Lp1_j_vec
.Lp1_j_scalar:
    cmpq %rbp, %rax
    jge .Lp1_j_done
    vmovsd (%rdx,%rax,8), %xmm4
    vmulpd %xmm2, %xmm4, %xmm4
    vmovsd (%rsi,%rax,8), %xmm5
    vaddpd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%rsi,%rax,8)
    incq %rax
    jmp .Lp1_j_scalar
.Lp1_j_done:

    incq %rcx
    addq $8, %rdi          # advance A row pointer
    jmp .Lp1_k
.Lp1_k_done:

    incq %r11
    jmp .Lp1_i
.Lp1_done:

    # Phase 2: D = beta*D + tmp*C
    vbroadcastsd %xmm1, %ymm3

    xorq %r11, %r11       # i = 0
.Lp2_i:
    cmpq %rbx, %r11
    jge .Lp2_done

    # Compute row pointers
    movq %r14, %rax       # tmp
    movq %r11, %rcx
    imulq %rbp, %rcx
    leaq (%rax,%rcx,8), %rsi   # tmp row

    movq %r10, %rax       # D
    movq %r11, %rcx
    imulq %r13, %rcx
    leaq (%rax,%rcx,8), %rdi   # D row

    # Scale D row by beta
    xorq %rax, %rax
    movq %r13, %rcx
    andq $-4, %rcx
.Lp2_scale_vec:
    testq %rcx, %rcx
    jz .Lp2_scale_scalar
    vmovupd (%rdi,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi,%rax,8)
    addq $4, %rax
    subq $4, %rcx
    jmp .Lp2_scale_vec
.Lp2_scale_scalar:
    cmpq %r13, %rax
    jge .Lp2_scale_done
    vmovsd (%rdi,%rax,8), %xmm4
    vmulpd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%rdi,%rax,8)
    incq %rax
    jmp .Lp2_scale_scalar
.Lp2_scale_done:

    # j loop
    xorq %rcx, %rcx       # j = 0
.Lp2_j:
    cmpq %rbp, %rcx
    jge .Lp2_j_done

    # load tmp[i][j] broadcast
    vmovsd (%rsi,%rcx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C row pointer
    movq %rcx, %rdx
    imulq %r13, %rdx
    leaq (%r9,%rdx,8), %rdx

    # l loop vector part
    xorq %rax, %rax
    movq %r13, %r8
    andq $-4, %r8
.Lp2_l_vec:
    testq %r8, %r8
    jz .Lp2_l_scalar
    vmovupd (%rdx,%rax,8), %ymm4
    vmovupd (%rdi,%rax,8), %ymm5
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdi,%rax,8)
    addq $4, %rax
    subq $4, %r8
    jmp .Lp2_l_vec
.Lp2_l_scalar:
    cmpq %r13, %rax
    jge .Lp2_l_done
    vmovsd (%rdx,%rax,8), %xmm4
    vmulpd %xmm2, %xmm4, %xmm4
    vmovsd (%rdi,%rax,8), %xmm5
    vaddpd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%rdi,%rax,8)
    incq %rax
    jmp .Lp2_l_scalar
.Lp2_l_done:

    incq %rcx
    jmp .Lp2_j
.Lp2_j_done:

    incq %r11
    jmp .Lp2_i
.Lp2_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
