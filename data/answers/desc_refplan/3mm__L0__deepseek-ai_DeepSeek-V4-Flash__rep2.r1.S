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
    subq $48, %rsp           # Make room for saved stack args (6*8=48)

    # After push: rsp was 8 mod 16, after 6 pushes + sub 48 -> still 8 mod 16, but we need 16 byte align
    # Actually: entry rsp % 16 == 8 (return addr pushed). After 6 pushes -> 8+48 = 56, 56%16 = 8. Need to add 8 more for alignment.
    # Wait - we need rsp % 16 == 0 before calls (but no calls here). For our own use it's fine.
    # Save stack arguments to callee-saved area
    movq 56(%rsp), %rax      # A (entry+8 + 48 = entry+56)
    movq %rax, 0(%rsp)
    movq 64(%rsp), %rax      # B
    movq %rax, 8(%rsp)
    movq 72(%rsp), %rax      # F
    movq %rax, 16(%rsp)
    movq 80(%rsp), %rax      # C
    movq %rax, 24(%rsp)
    movq 88(%rsp), %rax      # D
    movq %rax, 32(%rsp)
    movq 96(%rsp), %rax      # G
    movq %rax, 40(%rsp)

    # ============ Product E = A*B ============
    # p=ni(rdi), r=nk(rdx), q=nj(rsi)
    xorl %ebx, %ebx          # i = 0
L_E_row:
    cmpq %rdi, %rbx
    jge L_E_done
    # E[i] pointer
    movq %rbx, %rax
    imulq %rsi, %rax         # i*nj
    leaq (%r9,%rax,8), %r13  # E[i]
    # A[i] pointer
    movq %rbx, %rax
    imulq %rdx, %rax         # i*nk
    movq 0(%rsp), %rcx       # A
    leaq (%rcx,%rax,8), %r14 # A[i]

    # Zero row i of E
    xorl %r10d, %r10d
    movq %rsi, %r11
    andq $-4, %r11           # q & -4
L_E_zero_vec:
    cmpq %r11, %r10
    jge L_E_zero_tail
    vxorpd %ymm1, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%r10,8)
    addq $4, %r10
    jmp L_E_zero_vec
L_E_zero_tail:
    cmpq %rsi, %r10
    jge L_E_zero_done
    vxorpd %xmm1, %xmm1, %xmm1
    movsd %xmm1, (%r13,%r10,8)
    incq %r10
    jmp L_E_zero_tail
L_E_zero_done:

    # k loop over nk
    xorl %ebp, %ebp          # k = 0
L_E_k:
    cmpq %rdx, %rbp
    jge L_E_row_next
    # A[i][k] broadcast
    movsd (%r14,%rbp,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    # B[k] row pointer
    movq 8(%rsp), %r15       # B
    movq %rbp, %rax
    imulq %rsi, %rax         # k*nj
    leaq (%r15,%rax,8), %r15 # B[k]

    # Vector j loop
    xorl %r10d, %r10d
    movq %rsi, %r11
    andq $-4, %r11
L_E_j_vec:
    cmpq %r11, %r10
    jge L_E_j_tail
    vmovupd (%r15,%r10,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%r10,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%r10,8)
    addq $4, %r10
    jmp L_E_j_vec
L_E_j_tail:
    cmpq %rsi, %r10
    jge L_E_k_next
    movsd (%r15,%r10,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r13,%r10,8), %xmm1
    movsd %xmm1, (%r13,%r10,8)
    incq %r10
    jmp L_E_j_tail
L_E_k_next:
    incq %rbp
    jmp L_E_k
L_E_row_next:
    incq %rbx
    jmp L_E_row
L_E_done:

    # ============ Product F = C*D ============
    # p=nj(rsi), r=nm(r8), q=nl(rcx)
    xorl %ebx, %ebx          # i = 0
L_F_row:
    cmpq %rsi, %rbx
    jge L_F_done
    movq %rbx, %rax
    imulq %rcx, %rax         # i*nl
    movq 16(%rsp), %r13      # F
    leaq (%r13,%rax,8), %r13 # F[i]
    movq %rbx, %rax
    imulq %r8, %rax          # i*nm
    movq 24(%rsp), %r14      # C
    leaq (%r14,%rax,8), %r14 # C[i]

    # Zero row i of F
    xorl %r10d, %r10d
    movq %rcx, %r11
    andq $-4, %r11
L_F_zero_vec:
    cmpq %r11, %r10
    jge L_F_zero_tail
    vxorpd %ymm1, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%r10,8)
    addq $4, %r10
    jmp L_F_zero_vec
L_F_zero_tail:
    cmpq %rcx, %r10
    jge L_F_zero_done
    vxorpd %xmm1, %xmm1, %xmm1
    movsd %xmm1, (%r13,%r10,8)
    incq %r10
    jmp L_F_zero_tail
L_F_zero_done:

    # k loop over nm
    xorl %ebp, %ebp          # k = 0
L_F_k:
    cmpq %r8, %rbp
    jge L_F_row_next
    movsd (%r14,%rbp,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    movq 32(%rsp), %r15      # D
    movq %rbp, %rax
    imulq %rcx, %rax         # k*nl
    leaq (%r15,%rax,8), %r15 # D[k]

    xorl %r10d, %r10d
    movq %rcx, %r11
    andq $-4, %r11
L_F_j_vec:
    cmpq %r11, %r10
    jge L_F_j_tail
    vmovupd (%r15,%r10,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%r10,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%r10,8)
    addq $4, %r10
    jmp L_F_j_vec
L_F_j_tail:
    cmpq %rcx, %r10
    jge L_F_k_next
    movsd (%r15,%r10,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r13,%r10,8), %xmm1
    movsd %xmm1, (%r13,%r10,8)
    incq %r10
    jmp L_F_j_tail
L_F_k_next:
    incq %rbp
    jmp L_F_k
L_F_row_next:
    incq %rbx
    jmp L_F_row
L_F_done:

    # ============ Product G = E*F ============
    # p=ni(rdi), r=nj(rsi), q=nl(rcx)
    xorl %ebx, %ebx          # i = 0
L_G_row:
    cmpq %rdi, %rbx
    jge L_G_done
    movq %rbx, %rax
    imulq %rcx, %rax         # i*nl
    movq 40(%rsp), %r13      # G
    leaq (%r13,%rax,8), %r13 # G[i]
    movq %rbx, %rax
    imulq %rsi, %rax         # i*nj
    leaq (%r9,%rax,8), %r14  # E[i]

    # Zero row i of G
    xorl %r10d, %r10d
    movq %rcx, %r11
    andq $-4, %r11
L_G_zero_vec:
    cmpq %r11, %r10
    jge L_G_zero_tail
    vxorpd %ymm1, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%r10,8)
    addq $4, %r10
    jmp L_G_zero_vec
L_G_zero_tail:
    cmpq %rcx, %r10
    jge L_G_zero_done
    vxorpd %xmm1, %xmm1, %xmm1
    movsd %xmm1, (%r13,%r10,8)
    incq %r10
    jmp L_G_zero_tail
L_G_zero_done:

    # k loop over nj
    xorl %ebp, %ebp          # k = 0
L_G_k:
    cmpq %rsi, %rbp
    jge L_G_row_next
    movsd (%r14,%rbp,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    movq 16(%rsp), %r15      # F
    movq %rbp, %rax
    imulq %rcx, %rax         # k*nl
    leaq (%r15,%rax,8), %r15 # F[k]

    xorl %r10d, %r10d
    movq %rcx, %r11
    andq $-4, %r11
L_G_j_vec:
    cmpq %r11, %r10
    jge L_G_j_tail
    vmovupd (%r15,%r10,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%r10,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%r10,8)
    addq $4, %r10
    jmp L_G_j_vec
L_G_j_tail:
    cmpq %rcx, %r10
    jge L_G_k_next
    movsd (%r15,%r10,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r13,%r10,8), %xmm1
    movsd %xmm1, (%r13,%r10,8)
    incq %r10
    jmp L_G_j_tail
L_G_k_next:
    incq %rbp
    jmp L_G_k
L_G_row_next:
    incq %rbx
    jmp L_G_row
L_G_done:

    vzeroupper
    addq $48, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size mm3, .-mm3
