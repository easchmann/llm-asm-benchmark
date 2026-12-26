    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Save callee-saved regs
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # at 16(%rsp) after 6 pushes: B
    # at 24(%rsp): C
    # at 32(%rsp): D

    # Load B, C, D pointers
    mov    16(%rsp), %r10          # B
    mov    24(%rsp), %r11          # C
    mov    32(%rsp), %rbx          # D

    # Save loop dimensions in callee-saved regs
    mov    %rdi, %r12              # ni
    mov    %rsi, %r13              # nj
    mov    %rdx, %r14              # nk
    mov    %rcx, %r15              # nl

    # Save alpha, beta in xmm8, xmm9 (callee-saved regs are only general, so we'll keep them in xmm8/xmm9 which are caller-saved but we're not calling other funcs)
    vmovsd %xmm0, %xmm8
    vmovsd %xmm1, %xmm9

    # ---- Step 1: tmp = alpha * A * B  (ni x nj)
    xor    %rbp, %rbp              # i = 0
.L_i_loop:
    cmp    %r12, %rbp
    jge    .L_done_tmp

    xor    %rcx, %rcx              # j = 0
.L_j_loop:
    cmp    %r13, %rcx
    jge    .L_next_i

    vxorpd %xmm0, %xmm0, %xmm0     # acc = 0.0
    xor    %rdx, %rdx              # k = 0
.L_k_loop:
    cmp    %r14, %rdx
    jge    .L_store_tmp

    # Load A[i*nk + k]
    mov    %rbp, %rax
    imul   %r14, %rax
    add    %rdx, %rax
    vmovsd (%r9,%rax,8), %xmm1

    # Load B[k*nj + j]
    mov    %rdx, %rax
    imul   %r13, %rax
    add    %rcx, %rax
    vmovsd (%r10,%rax,8), %xmm2

    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    inc    %rdx
    jmp    .L_k_loop

.L_store_tmp:
    vmulsd %xmm8, %xmm0, %xmm0     # scale by alpha
    mov    %rbp, %rax
    imul   %r13, %rax
    add    %rcx, %rax
    vmovsd %xmm0, (%r8,%rax,8)     # store to tmp

    inc    %rcx
    jmp    .L_j_loop
.L_next_i:
    inc    %rbp
    jmp    .L_i_loop
.L_done_tmp:

    # ---- Step 2: D = beta*D + tmp * C  (ni x nl)
    # r11 = C, rbx = D, r15 = nl, r12 = ni, r13 = nj

    xor    %rbp, %rbp              # i = 0
.L_i2:
    cmp    %r12, %rbp
    jge    .L_finish

    xor    %rcx, %rcx              # l = 0
.L_l2:
    cmp    %r15, %rcx
    jge    .L_next_i2

    vxorpd %xmm0, %xmm0, %xmm0     # acc = 0.0
    xor    %rdx, %rdx              # j = 0
.L_j2:
    cmp    %r13, %rdx
    jge    .L_update_D

    # tmp[i*nj + j]
    mov    %rbp, %rax
    imul   %r13, %rax
    add    %rdx, %rax
    vmovsd (%r8,%rax,8), %xmm1

    # C[j*nl + l]
    mov    %rdx, %rax
    imul   %r15, %rax
    add    %rcx, %rax
    vmovsd (%r11,%rax,8), %xmm2

    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    inc    %rdx
    jmp    .L_j2

.L_update_D:
    # Load D[i*nl + l]
    mov    %rbp, %rax
    imul   %r15, %rax
    add    %rcx, %rax
    vmovsd (%rbx,%rax,8), %xmm3

    vmulsd %xmm9, %xmm3, %xmm3     # beta * D
    vaddsd %xmm3, %xmm0, %xmm0     # + tmp*C
    vmovsd %xmm0, (%rbx,%rax,8)    # store

    inc    %rcx
    jmp    .L_l2
.L_next_i2:
    inc    %rbp
    jmp    .L_i2
.L_finish:

    # Restore callee-saved regs
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size mm2, .-mm2
