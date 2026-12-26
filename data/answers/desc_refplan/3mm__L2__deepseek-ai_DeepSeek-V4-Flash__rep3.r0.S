.text
.globl mm3
mm3:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # load stack arguments after the 6 register parameters
    movq 80(%rsp), %rax    # A
    movq %rax, 64(%rsp)
    movq 88(%rsp), %rax    # B
    movq %rax, 72(%rsp)
    movq 96(%rsp), %rax    # F
    movq %rax, 80(%rsp)
    movq 104(%rsp), %rax   # C
    movq %rax, 88(%rsp)
    movq 112(%rsp), %rax   # D
    movq %rax, 96(%rsp)
    movq 120(%rsp), %rax   # G
    movq %rax, 104(%rsp)

    # --- E = A * B : ni x nj = ni x nk * nk x nj ---
    movq %rdi, %rbp        # ni
    movq %rsi, %r12        # nj
    movq %rdx, %r13        # nk
    movq %r9, %r14         # E
    movq 64(%rsp), %r15    # A
    movq 72(%rsp), %rbx    # B

    # for i in 0..ni-1
    xorl %edi, %edi        # i = 0
.L_E_row:
    cmpq %rdi, %rbp
    jge .L_E_next_row_check
    jmp .L_E_done
.L_E_next_row_check:
    jge .L_E_row_loop
    jmp .L_E_done
.L_E_row_loop:
    # zero row i of E (ni x nj)
    movq %r14, %rax        # E + i*nj*8
    imulq %r12, %rdi       # i*nj
    leaq (%r14,%rdi,8), %r8
    xorl %r9d, %r9d
.L_E_zero_vec:
    cmpq %r12, %r9
    jge .L_E_zero_done
    vxorps %ymm0, %ymm0, %ymm0
    vmovups %ymm0, (%r8,%r9,8)
    addq $4, %r9
    jmp .L_E_zero_vec
.L_E_zero_done:
    # scalar zero tail for nj % 4
    movq %r12, %r10
    andq $-4, %r10
.L_E_zero_scalar:
    cmpq %r10, %r12
    je .L_E_zero_tail_done
    movq %r12, %r11
    subq %r10, %r11
    xorl %r11d, %r11d
.L_E_zero_scalar_loop:
    cmpq %r10, %r12
    jge .L_E_zero_scalar_loop_done
    movl $0, (%r8,%r10,8)
    incq %r10
    jmp .L_E_zero_scalar_loop
.L_E_zero_scalar_loop_done:
.L_E_zero_tail_done:

    # k loop
    xorl %edx, %edx        # k = 0
.L_E_k_loop:
    cmpq %r13, %rdx
    jge .L_E_next_row
    # broadcast A[i][k]
    movq %r15, %rax        # A + i*nk + k
    imulq %r13, %rdi       # i*nk
    leaq (%r15,%rdi,8), %rcx
    movq (%rcx,%rdx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # vector part: j = 0..nj-4 step 4
    movq $0, %r9
.L_E_j_vec:
    cmpq %r10, %r9
    jge .L_E_j_scalar
    movq %rbx, %rax        # B + k*nj + j
    imulq %r12, %rdx       # k*nj
    leaq (%rbx,%rdx,8), %rcx
    vmovupd (%rcx,%r9,8), %ymm1
    vmovupd (%r8,%r9,8), %ymm2
    vfmadd231pd %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%r8,%r9,8)
    addq $4, %r9
    jmp .L_E_j_vec
.L_E_j_scalar:
    movq %r10, %r9
.L_E_j_scalar_loop:
    cmpq %r12, %r9
    jge .L_E_k_next
    movq %rbx, %rax
    imulq %r12, %rdx
    leaq (%rbx,%rdx,8), %rcx
    movsd (%rcx,%r9,8), %xmm1
    movsd (%r8,%r9,8), %xmm2
    vfmadd231sd %xmm0, %xmm1, %xmm2
    movsd %xmm2, (%r8,%r9,8)
    incq %r9
    jmp .L_E_j_scalar_loop
.L_E_k_next:
    incq %rdx
    jmp .L_E_k_loop
.L_E_next_row:
    # restore rdi (i) and move pointers
    incq %rdi
    addq $8, %r14           # next row E
    addq $8, %r15
    jmp .L_E_row_loop
.L_E_done:

    # --- F = C * D : nj x nl = nj x nm * nm x nl ---
    movq %rsi, %rbp        # nj
    movq %rcx, %r12        # nl
    movq %r8,  %r13        # nm
    movq 80(%rsp), %r14    # F
    movq 88(%rsp), %r15    # C
    movq 96(%rsp), %rbx    # D

    xorl %edi, %edi
.L_F_row:
    cmpq %rdi, %rbp
    jle .L_F_done
    # zero row i of F (nj x nl)
    movq %r14, %rax
    imulq %r12, %rdi
    leaq (%r14,%rdi,8), %r8
    xorl %r9d, %r9d
.L_F_zero_vec:
    cmpq %r12, %r9
    jge .L_F_zero_done
    vxorps %ymm0, %ymm0, %ymm0
    vmovups %ymm0, (%r8,%r9,8)
    addq $4, %r9
    jmp .L_F_zero_vec
.L_F_zero_done:
    movq %r12, %r10
    andq $-4, %r10
.L_F_zero_scalar:
    cmpq %r10, %r12
    je .L_F_zero_tail_done
    movq %r10, %r11
.L_F_zero_scalar_loop:
    cmpq %r12, %r11
    jge .L_F_zero_tail_done
    movl $0, (%r8,%r11,8)
    incq %r11
    jmp .L_F_zero_scalar_loop
.L_F_zero_tail_done:

    xorl %edx, %edx
.L_F_k_loop:
    cmpq %r13, %rdx
    jge .L_F_next_row
    movq %r15, %rax
    imulq %r13, %rdi
    leaq (%r15,%rdi,8), %rcx
    movq (%rcx,%rdx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    movq $0, %r9
.L_F_j_vec:
    cmpq %r10, %r9
    jge .L_F_j_scalar
    movq %rbx, %rax
    imulq %r12, %rdx
    leaq (%rbx,%rdx,8), %rcx
    vmovupd (%rcx,%r9,8), %ymm1
    vmovupd (%r8,%r9,8), %ymm2
    vfmadd231pd %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%r8,%r9,8)
    addq $4, %r9
    jmp .L_F_j_vec
.L_F_j_scalar:
    movq %r10, %r9
.L_F_j_scalar_loop:
    cmpq %r12, %r9
    jge .L_F_k_next
    movq %rbx, %rax
    imulq %r12, %rdx
    leaq (%rbx,%rdx,8), %rcx
    movsd (%rcx,%r9,8), %xmm1
    movsd (%r8,%r9,8), %xmm2
    vfmadd231sd %xmm0, %xmm1, %xmm2
    movsd %xmm2, (%r8,%r9,8)
    incq %r9
    jmp .L_F_j_scalar_loop
.L_F_k_next:
    incq %rdx
    jmp .L_F_k_loop
.L_F_next_row:
    incq %rdi
    addq $8, %r14
    addq $8, %r15
    jmp .L_F_row
.L_F_done:

    # --- G = E * F : ni x nl = ni x nj * nj x nl ---
    movq %rdi, %rbp        # ni
    movq %rcx, %r12        # nl
    movq %rsi, %r13        # nj
    movq 104(%rsp), %r14   # G
    movq %r9, %r15         # E (still in r9? need to use saved E or stack)
    # E is in r9 (original), but r9 is free now, restore
    movq %r9, %r15
    movq 80(%rsp), %rbx    # F

    xorl %edi, %edi
.L_G_row:
    cmpq %rdi, %rbp
    jle .L_G_done
    movq %r14, %rax
    imulq %r12, %rdi
    leaq (%r14,%rdi,8), %r8
    xorl %r9d, %r9d
.L_G_zero_vec:
    cmpq %r12, %r9
    jge .L_G_zero_done
    vxorps %ymm0, %ymm0, %ymm0
    vmovups %ymm0, (%r8,%r9,8)
    addq $4, %r9
    jmp .L_G_zero_vec
.L_G_zero_done:
    movq %r12, %r10
    andq $-4, %r10
.L_G_zero_scalar:
    cmpq %r10, %r12
    je .L_G_zero_tail_done
    movq %r10, %r11
.L_G_zero_scalar_loop:
    cmpq %r12, %r11
    jge .L_G_zero_tail_done
    movl $0, (%r8,%r11,8)
    incq %r11
    jmp .L_G_zero_scalar_loop
.L_G_zero_tail_done:

    xorl %edx, %edx
.L_G_k_loop:
    cmpq %r13, %rdx
    jge .L_G_next_row
    movq %r15, %rax
    imulq %r13, %rdi
    leaq (%r15,%rdi,8), %rcx
    movq (%rcx,%rdx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    movq $0, %r9
.L_G_j_vec:
    cmpq %r10, %r9
    jge .L_G_j_scalar
    movq %rbx, %rax
    imulq %r12, %rdx
    leaq (%rbx,%rdx,8), %rcx
    vmovupd (%rcx,%r9,8), %ymm1
    vmovupd (%r8,%r9,8), %ymm2
    vfmadd231pd %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%r8,%r9,8)
    addq $4, %r9
    jmp .L_G_j_vec
.L_G_j_scalar:
    movq %r10, %r9
.L_G_j_scalar_loop:
    cmpq %r12, %r9
    jge .L_G_k_next
    movq %rbx, %rax
    imulq %r12, %rdx
    leaq (%rbx,%rdx,8), %rcx
    movsd (%rcx,%r9,8), %xmm1
    movsd (%r8,%r9,8), %xmm2
    vfmadd231sd %xmm0, %xmm1, %xmm2
    movsd %xmm2, (%r8,%r9,8)
    incq %r9
    jmp .L_G_j_scalar_loop
.L_G_k_next:
    incq %rdx
    jmp .L_G_k_loop
.L_G_next_row:
    incq %rdi
    addq $8, %r14
    addq $8, %r15
    jmp .L_G_row
.L_G_done:

    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
