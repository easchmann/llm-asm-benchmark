.text
.globl mm3
.type mm3, @function
mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save size registers
    mov %rdi, %r12      # ni
    mov %rsi, %r13      # nj
    mov %rdx, %r14      # nk
    mov %rcx, %r15      # nl
    mov %r8, %rbp       # nm

    # Stack args after pushes: A=56, B=64, F=72, C=80, D=88, G=96

    # ---------- Product 1: E = A*B (p=ni, r=nk, q=nj) ----------
    mov 56(%rsp), %rax      # A
    mov 64(%rsp), %rbx      # B
    mov %r9, %rdi           # E base pointer (keep it constant)
    xor %r8d, %r8d          # i = 0
.L1_outer:
    cmp %r12, %r8
    jae .L1_done
    # r10 = i * nj
    mov %r8, %r10
    imul %r13, %r10
    # rcx = E + i*nj*8
    lea (%rdi,%r10,8), %rcx  # row pointer for E[i]
    # zero row i of E
    mov %r13, %rsi
    shr $2, %rsi
    xor %r10d, %r10d
    vxorps %ymm0, %ymm0, %ymm0
.L1_zero_vec:
    test %rsi, %rsi
    jz .L1_zero_s
    vmovups %ymm0, (%rcx,%r10,8)
    add $4, %r10
    dec %rsi
    jmp .L1_zero_vec
.L1_zero_s:
    mov %r13, %rsi
    and $3, %rsi
    xor %r10d, %r10d
.L1_zero_sl:
    test %rsi, %rsi
    jz .L1_zero_done
    movq $0, (%rcx,%r10,8)
    inc %r10
    dec %rsi
    jmp .L1_zero_sl
.L1_zero_done:

    xor %rdx, %rdx          # k = 0
.L1_k:
    cmp %r14, %rdx
    jae .L1_next_i
    # rsi = i * nk + k
    mov %r8, %rsi
    imul %r14, %rsi
    add %rdx, %rsi
    vbroadcastsd (%rax,%rsi,8), %ymm0   # broadcast A[i][k]

    # vector part: q = nj, process 4 at a time
    mov %r13, %rsi
    shr $2, %rsi
    xor %r10d, %r10d
.L1_kv:
    test %rsi, %rsi
    jz .L1_ks
    # r11 = k * nj + j
    mov %rdx, %r11
    imul %r13, %r11
    add %r10, %r11
    vmovups (%rbx,%r11,8), %ymm1
    vmovups (%rcx,%r10,8), %ymm2
    vmulpd %ymm1, %ymm0, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovups %ymm2, (%rcx,%r10,8)
    add $4, %r10
    dec %rsi
    jmp .L1_kv
.L1_ks:
    # scalar tail
    mov %r13, %rsi
    and $3, %rsi
    xor %r10d, %r10d
.L1_ksl:
    test %rsi, %rsi
    jz .L1_k_done
    mov %rdx, %r11
    imul %r13, %r11
    add %r10, %r11
    movsd (%rbx,%r11,8), %xmm1
    movsd (%rcx,%r10,8), %xmm2
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rcx,%r10,8)
    inc %r10
    dec %rsi
    jmp .L1_ksl
.L1_k_done:
    inc %rdx
    jmp .L1_k
.L1_next_i:
    inc %r8
    jmp .L1_outer
.L1_done:

    # ---------- Product 2: F = C*D (p=nj, r=nm, q=nl) ----------
    mov 80(%rsp), %rax      # C
    mov 88(%rsp), %rbx      # D
    mov 72(%rsp), %rdi      # F base pointer (keep it constant)
    xor %r8d, %r8d          # i = 0
.L2_outer:
    cmp %r13, %r8
    jae .L2_done
    # r10 = i * nl
    mov %r8, %r10
    imul %r15, %r10
    # rcx = F + i*nl*8
    lea (%rdi,%r10,8), %rcx  # row pointer for F[i]
    # zero row i of F
    mov %r15, %rsi
    shr $2, %rsi
    xor %r10d, %r10d
    vxorps %ymm0, %ymm0, %ymm0
.L2_zero_vec:
    test %rsi, %rsi
    jz .L2_zero_s
    vmovups %ymm0, (%rcx,%r10,8)
    add $4, %r10
    dec %rsi
    jmp .L2_zero_vec
.L2_zero_s:
    mov %r15, %rsi
    and $3, %rsi
    xor %r10d, %r10d
.L2_zero_sl:
    test %rsi, %rsi
    jz .L2_zero_done
    movq $0, (%rcx,%r10,8)
    inc %r10
    dec %rsi
    jmp .L2_zero_sl
.L2_zero_done:

    xor %rdx, %rdx          # k = 0
.L2_k:
    cmp %rbp, %rdx
    jae .L2_next_i
    # rsi = i * nm + k
    mov %r8, %rsi
    imul %rbp, %rsi
    add %rdx, %rsi
    vbroadcastsd (%rax,%rsi,8), %ymm0   # broadcast C[i][k]

    # vector part
    mov %r15, %rsi
    shr $2, %rsi
    xor %r10d, %r10d
.L2_kv:
    test %rsi, %rsi
    jz .L2_ks
    mov %rdx, %r11
    imul %r15, %r11
    add %r10, %r11
    vmovups (%rbx,%r11,8), %ymm1
    vmovups (%rcx,%r10,8), %ymm2
    vmulpd %ymm1, %ymm0, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovups %ymm2, (%rcx,%r10,8)
    add $4, %r10
    dec %rsi
    jmp .L2_kv
.L2_ks:
    # scalar tail
    mov %r15, %rsi
    and $3, %rsi
    xor %r10d, %r10d
.L2_ksl:
    test %rsi, %rsi
    jz .L2_k_done
    mov %rdx, %r11
    imul %r15, %r11
    add %r10, %r11
    movsd (%rbx,%r11,8), %xmm1
    movsd (%rcx,%r10,8), %xmm2
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rcx,%r10,8)
    inc %r10
    dec %rsi
    jmp .L2_ksl
.L2_k_done:
    inc %rdx
    jmp .L2_k
.L2_next_i:
    inc %r8
    jmp .L2_outer
.L2_done:

    # ---------- Product 3: G = E*F (p=ni, r=nj, q=nl) ----------
    mov 96(%rsp), %rax      # G
    mov 72(%rsp), %rbx      # F
    mov %r9, %rdi           # E base pointer (for broadcast)
    xor %r8d, %r8d          # i = 0
.L3_outer:
    cmp %r12, %r8
    jae .L3_done
    # r10 = i * nl
    mov %r8, %r10
    imul %r15, %r10
    # rcx = G + i*nl*8
    mov 96(%rsp), %rdx
    lea (%rdx,%r10,8), %rcx  # row pointer for G[i]
    # zero row i of G
    mov %r15, %rsi
    shr $2, %rsi
    xor %r10d, %r10d
    vxorps %ymm0, %ymm0, %ymm0
.L3_zero_vec:
    test %rsi, %rsi
    jz .L3_zero_s
    vmovups %ymm0, (%rcx,%r10,8)
    add $4, %r10
    dec %rsi
    jmp .L3_zero_vec
.L3_zero_s:
    mov %r15, %rsi
    and $3, %rsi
    xor %r10d, %r10d
.L3_zero_sl:
    test %rsi, %rsi
    jz .L3_zero_done
    movq $0, (%rcx,%r10,8)
    inc %r10
    dec %rsi
    jmp .L3_zero_sl
.L3_zero_done:

    xor %rdx, %rdx          # k = 0
.L3_k:
    cmp %r13, %rdx
    jae .L3_next_i
    # rsi = i * nj + k
    mov %r8, %rsi
    imul %r13, %rsi
    add %rdx, %rsi
    vbroadcastsd (%rdi,%rsi,8), %ymm0   # broadcast E[i][k]

    # vector part
    mov %r15, %rsi
    shr $2, %rsi
    xor %r10d, %r10d
.L3_kv:
    test %rsi, %rsi
    jz .L3_ks
    mov %rdx, %r11
    imul %r15, %r11
    add %r10, %r11
    vmovups (%rbx,%r11,8), %ymm1
    vmovups (%rcx,%r10,8), %ymm2
    vmulpd %ymm1, %ymm0, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovups %ymm2, (%rcx,%r10,8)
    add $4, %r10
    dec %rsi
    jmp .L3_kv
.L3_ks:
    # scalar tail
    mov %r15, %rsi
    and $3, %rsi
    xor %r10d, %r10d
.L3_ksl:
    test %rsi, %rsi
    jz .L3_k_done
    mov %rdx, %r11
    imul %r15, %r11
    add %r10, %r11
    movsd (%rbx,%r11,8), %xmm1
    movsd (%rcx,%r10,8), %xmm2
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rcx,%r10,8)
    inc %r10
    dec %rsi
    jmp .L3_ksl
.L3_k_done:
    inc %rdx
    jmp .L3_k
.L3_next_i:
    inc %r8
    jmp .L3_outer
.L3_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size mm3, .-mm3
