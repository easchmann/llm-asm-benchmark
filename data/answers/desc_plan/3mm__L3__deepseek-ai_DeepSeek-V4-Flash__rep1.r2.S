.globl mm3
.text

mm3:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # Stack: 8(%rsp)=A, 16(%rsp)=B, 24(%rsp)=F, 32(%rsp)=C, 40(%rsp)=D, 48(%rsp)=G

    # Save arguments and pointers to stack
    subq $64, %rsp
    movq %rdi, 0(%rsp)   # ni
    movq %rsi, 8(%rsp)   # nj
    movq %rdx, 16(%rsp)  # nk
    movq %rcx, 24(%rsp)  # nl
    movq %r8, 32(%rsp)   # nm
    movq %r9, 40(%rsp)   # E
    movq 64(%rsp), %rax  # A (skip saved regs: 6*8=48 + 8 = 56? Let's compute)
    # After pushing 6 regs, rsp+48 is old rsp. Args are at old rsp+8,16,24,32,40,48
    # So: old rsp+8 = new rsp+56, +16=64, +24=72, +32=80, +40=88, +48=96
    movq 56(%rsp), %rax  # A
    movq %rax, 48(%rsp)
    movq 64(%rsp), %rax  # B
    movq %rax, 56(%rsp)
    movq 72(%rsp), %rax  # F
    movq %rax, 64(%rsp)
    movq 80(%rsp), %rax  # C
    movq %rax, 72(%rsp)
    movq 88(%rsp), %rax  # D
    movq %rax, 80(%rsp)
    movq 96(%rsp), %rax  # G
    movq %rax, 88(%rsp)

    # ---------- Compute E = A*B ----------
    # Use scalar multiply, simple and correct.

    movq 0(%rsp), %r12   # ni
    movq 8(%rsp), %r13   # nj
    movq 16(%rsp), %r14  # nk
    movq 48(%rsp), %rax  # A
    movq 56(%rsp), %rbx  # B
    movq 40(%rsp), %r15  # E

    xorq %r8, %r8        # i
.L_E_outer_i:
    cmpq %r12, %r8
    jge .L_E_done_i

    xorq %r9, %r9        # j
.L_E_outer_j:
    cmpq %r13, %r9
    jge .L_E_done_j

    # Address A[i][0]: A + i*nk*8
    movq %r8, %rcx
    imulq %r14, %rcx
    leaq (%rax,%rcx,8), %r10   # A row pointer

    # Address B[0][j]: B + j*8
    leaq (%rbx,%r9,8), %r11    # B col pointer

    # Address E[i][j]: E + (i*nj+j)*8
    movq %r8, %rcx
    imulq %r13, %rcx
    addq %r9, %rcx
    leaq (%r15,%rcx,8), %rdi   # E[i][j]

    xorpd %xmm0, %xmm0
    xorq %rsi, %rsi     # k
.L_E_inner:
    cmpq %r14, %rsi
    jge .L_E_inner_done

    movsd (%r10), %xmm1
    movsd (%r11), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    addq $8, %r10
    movq %r13, %rdx
    shlq $3, %rdx
    addq %rdx, %r11
    incq %rsi
    jmp .L_E_inner
.L_E_inner_done:
    movsd %xmm0, (%rdi)

    incq %r9
    jmp .L_E_outer_j
.L_E_done_j:
    incq %r8
    jmp .L_E_outer_i
.L_E_done_i:

    # ---------- Compute F = C*D ----------
    movq 8(%rsp), %r12   # nj
    movq 24(%rsp), %r13  # nl
    movq 32(%rsp), %r14  # nm
    movq 72(%rsp), %rax  # C
    movq 80(%rsp), %rbx  # D
    movq 64(%rsp), %r15  # F

    xorq %r8, %r8        # i
.L_F_outer_i:
    cmpq %r12, %r8
    jge .L_F_done_i

    xorq %r9, %r9        # j
.L_F_outer_j:
    cmpq %r13, %r9
    jge .L_F_done_j

    movq %r8, %rcx
    imulq %r14, %rcx
    leaq (%rax,%rcx,8), %r10   # C row

    leaq (%rbx,%r9,8), %r11    # D col

    movq %r8, %rcx
    imulq %r13, %rcx
    addq %r9, %rcx
    leaq (%r15,%rcx,8), %rdi   # F[i][j]

    xorpd %xmm0, %xmm0
    xorq %rsi, %rsi
.L_F_inner:
    cmpq %r14, %rsi
    jge .L_F_inner_done

    movsd (%r10), %xmm1
    movsd (%r11), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    addq $8, %r10
    movq %r13, %rdx
    shlq $3, %rdx
    addq %rdx, %r11
    incq %rsi
    jmp .L_F_inner
.L_F_inner_done:
    movsd %xmm0, (%rdi)

    incq %r9
    jmp .L_F_outer_j
.L_F_done_j:
    incq %r8
    jmp .L_F_outer_i
.L_F_done_i:

    # ---------- Compute G = E*F ----------
    movq 0(%rsp), %r12   # ni
    movq 24(%rsp), %r13  # nl
    movq 8(%rsp), %r14   # nj (inner dimension for G)
    movq 40(%rsp), %rax  # E
    movq 64(%rsp), %rbx  # F
    movq 88(%rsp), %r15  # G

    xorq %r8, %r8        # i
.L_G_outer_i:
    cmpq %r12, %r8
    jge .L_G_done_i

    xorq %r9, %r9        # j
.L_G_outer_j:
    cmpq %r13, %r9
    jge .L_G_done_j

    movq %r8, %rcx
    imulq %r14, %rcx
    leaq (%rax,%rcx,8), %r10   # E row

    leaq (%rbx,%r9,8), %r11    # F col

    movq %r8, %rcx
    imulq %r13, %rcx
    addq %r9, %rcx
    leaq (%r15,%rcx,8), %rdi   # G[i][j]

    xorpd %xmm0, %xmm0
    xorq %rsi, %rsi
.L_G_inner:
    cmpq %r14, %rsi
    jge .L_G_inner_done

    movsd (%r10), %xmm1
    movsd (%r11), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    addq $8, %r10
    movq %r14, %rdx
    shlq $3, %rdx
    addq %rdx, %r11
    incq %rsi
    jmp .L_G_inner
.L_G_inner_done:
    movsd %xmm0, (%rdi)

    incq %r9
    jmp .L_G_outer_j
.L_G_done_j:
    incq %r8
    jmp .L_G_outer_i
.L_G_done_i:

    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
