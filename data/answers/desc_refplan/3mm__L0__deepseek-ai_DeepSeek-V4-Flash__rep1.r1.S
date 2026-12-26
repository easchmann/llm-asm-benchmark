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

    mov %rdi, %r12      # ni
    mov %rsi, %r13      # nj
    mov %rdx, %r14      # nk
    mov %rcx, %r15      # nl
    mov %r8, %rbp       # nm

    # Stack args after pushes: A=56, B=64, F=72, C=80, D=88, G=96

    # ---------- Product 1: E = A*B (p=ni, r=nk, q=nj) ----------
    mov 56(%rsp), %rax      # A
    mov 64(%rsp), %rbx      # B
    xor %r8d, %r8d          # i = 0
.L1_outer:
    cmp %r12, %r8
    jae .L1_done
    imul %r13, %r8, %rdi
    lea (%r9,%rdi,8), %rdi  # E[i]
    # zero row i of E
    mov %r13, %rcx          # q = nj
    mov %rcx, %rsi
    shr $2, %rsi
    xor %r10d, %r10d
    vxorps %ymm0, %ymm0, %ymm0
.L1_zero_vec:
    test %rsi, %rsi
    jz .L1_zero_s
    vmovups %ymm0, (%rdi,%r10,8)
    add $4, %r10
    dec %rsi
    jmp .L1_zero_vec
.L1_zero_s:
    mov %rcx, %rsi
    and $3, %rsi
    xor %r10d, %r10d
.L1_zero_sl:
    test %rsi, %rsi
    jz .L1_zero_done
    movq $0, (%rdi,%r10,8)
    inc %r10
    dec %rsi
    jmp .L1_zero_sl
.L1_zero_done:

    xor %rdx, %rdx          # k
.L1_k:
    cmp %r14, %rdx
    jae .L1_next_i
    imul %r14, %r8, %rcx
    add %rdx, %rcx
    vbroadcastsd (%rax,%rcx,8), %ymm0   # broadcast A[i][k]

    mov %r13, %rcx
    shr $2, %rcx
    xor %r10d, %r10d
.L1_kv:
    test %rcx, %rcx
    jz .L1_ks
    imul %r13, %rdx, %rsi
    add %r10, %rsi
    vmovups (%rbx,%rsi,8), %ymm1
    vmovups (%rdi,%r10,8), %ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovups %ymm2, (%rdi,%r10,8)
    add $4, %r10
    dec %rcx
    jmp .L1_kv
.L1_ks:
    mov %r13, %rcx
    and $3, %rcx
    xor %r10d, %r10d
.L1_ksl:
    test %rcx, %rcx
    jz .L1_k_done
    imul %r13, %rdx, %rsi
    add %r10, %rsi
    vmovsd (%rbx,%rsi,8), %xmm1
    vmovsd (%rdi,%r10,8), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2
    vmovsd %xmm2, (%rdi,%r10,8)
    inc %r10
    dec %rcx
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
    mov 72(%rsp), %rdi      # F
    xor %r8d, %r8d
.L2_outer:
    cmp %r13, %r8
    jae .L2_done
    imul %r15, %r8, %rcx
    lea (%rdi,%rcx,8), %rdi # F[i]
    # zero row i of F
    mov %r15, %rcx
    mov %rcx, %rsi
    shr $2, %rsi
    xor %r10d, %r10d
    vxorps %ymm0, %ymm0, %ymm0
.L2_zero_vec:
    test %rsi, %rsi
    jz .L2_zero_s
    vmovups %ymm0, (%rdi,%r10,8)
    add $4, %r10
    dec %rsi
    jmp .L2_zero_vec
.L2_zero_s:
    mov %rcx, %rsi
    and $3, %rsi
    xor %r10d, %r10d
.L2_zero_sl:
    test %rsi, %rsi
    jz .L2_zero_done
    movq $0, (%rdi,%r10,8)
    inc %r10
    dec %rsi
    jmp .L2_zero_sl
.L2_zero_done:

    xor %rdx, %rdx
.L2_k:
    cmp %rbp, %rdx
    jae .L2_next_i
    imul %rbp, %r8, %rcx
    add %rdx, %rcx
    vbroadcastsd (%rax,%rcx,8), %ymm0   # broadcast C[i][k]

    mov %r15, %rcx
    shr $2, %rcx
    xor %r10d, %r10d
.L2_kv:
    test %rcx, %rcx
    jz .L2_ks
    imul %r15, %rdx, %rsi
    add %r10, %rsi
    vmovups (%rbx,%rsi,8), %ymm1
    vmovups (%rdi,%r10,8), %ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovups %ymm2, (%rdi,%r10,8)
    add $4, %r10
    dec %rcx
    jmp .L2_kv
.L2_ks:
    mov %r15, %rcx
    and $3, %rcx
    xor %r10d, %r10d
.L2_ksl:
    test %rcx, %rcx
    jz .L2_k_done
    imul %r15, %rdx, %rsi
    add %r10, %rsi
    vmovsd (%rbx,%rsi,8), %xmm1
    vmovsd (%rdi,%r10,8), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2
    vmovsd %xmm2, (%rdi,%r10,8)
    inc %r10
    dec %rcx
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
    xor %r8d, %r8d
.L3_outer:
    cmp %r12, %r8
    jae .L3_done
    imul %r15, %r8, %rdi
    lea (%rax,%rdi,8), %rdi # G[i]
    # zero row i of G
    mov %r15, %rcx
    mov %rcx, %rsi
    shr $2, %rsi
    xor %r10d, %r10d
    vxorps %ymm0, %ymm0, %ymm0
.L3_zero_vec:
    test %rsi, %rsi
    jz .L3_zero_s
    vmovups %ymm0, (%rdi,%r10,8)
    add $4, %r10
    dec %rsi
    jmp .L3_zero_vec
.L3_zero_s:
    mov %rcx, %rsi
    and $3, %rsi
    xor %r10d, %r10d
.L3_zero_sl:
    test %rsi, %rsi
    jz .L3_zero_done
    movq $0, (%rdi,%r10,8)
    inc %r10
    dec %rsi
    jmp .L3_zero_sl
.L3_zero_done:

    xor %rdx, %rdx
.L3_k:
    cmp %r13, %rdx
    jae .L3_next_i
    imul %r13, %r8, %rcx
    add %rdx, %rcx
    vbroadcastsd (%r9,%rcx,8), %ymm0   # broadcast E[i][k]

    mov %r15, %rcx
    shr $2, %rcx
    xor %r10d, %r10d
.L3_kv:
    test %rcx, %rcx
    jz .L3_ks
    imul %r15, %rdx, %rsi
    add %r10, %rsi
    vmovups (%rbx,%rsi,8), %ymm1
    vmovups (%rdi,%r10,8), %ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovups %ymm2, (%rdi,%r10,8)
    add $4, %r10
    dec %rcx
    jmp .L3_kv
.L3_ks:
    mov %r15, %rcx
    and $3, %rcx
    xor %r10d, %r10d
.L3_ksl:
    test %rcx, %rcx
    jz .L3_k_done
    imul %r15, %rdx, %rsi
    add %r10, %rsi
    vmovsd (%rbx,%rsi,8), %xmm1
    vmovsd (%rdi,%r10,8), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2
    vmovsd %xmm2, (%rdi,%r10,8)
    inc %r10
    dec %rcx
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
