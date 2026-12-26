.globl mm3
.type mm3, @function
mm3:
    # Prologue: save callee-saved registers and caller-saved args we need later
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r8          # nm
    pushq %r9          # E

    # Save dimensions to callee-saved registers
    movq %rdi, %r12    # ni
    movq %rsi, %r13    # nj
    movq %rdx, %r14    # nk
    movq %rcx, %r15    # nl
    # r8 = nm, r9 = E are now on stack

    # Load stack arguments (after 8 pushes, rsp points to saved r9)
    movq 72(%rsp), %rax    # A
    movq 80(%rsp), %rbx    # B
    movq 88(%rsp), %rcx    # F
    movq 96(%rsp), %rdx    # C
    movq 104(%rsp), %rsi   # D
    movq 112(%rsp), %rdi   # G

    # Load E from stack (saved r9)
    movq (%rsp), %r11      # E

    # Save F, C, D to caller-saved registers for later multiplications
    movq %rcx, %r8         # F
    movq %rdx, %r9         # C
    movq %rsi, %r10        # D

    # ---------------------------------------------------------
    # First matmul: E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    # ---------------------------------------------------------
    # Registers:
    #   r12 = ni, r13 = nj, r14 = nk
    #   r11 = E (base), rax = A (base), rbx = B (base)
    #   rsi = cur_E_row, rdx = cur_A_row, rcx = cur_B_row
    #   r8 = i, r9 = k, rbp = j
    movq %r11, %rsi        # cur_E_row = E
    movq %rax, %rdx        # cur_A_row = A

    xorq %r8, %r8          # i = 0
.Lloop_i1:
    cmpq %r8, %r12
    jge .Lend_i1

    # Zero row i of E
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rbp, %rbp        # j = 0
    movq %r13, %rax        # rax = nj
    subq $4, %rax          # rax = nj-4
.Lzero_E_vec:
    cmpq %rbp, %rax
    jg .Lzero_E_scalar
    vmovupd %ymm0, (%rsi, %rbp, 8)
    addq $4, %rbp
    jmp .Lzero_E_vec
.Lzero_E_scalar:
    cmpq %rbp, %r13
    jge .Lzero_E_done
    vxorpd %xmm1, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi, %rbp, 8)
    incq %rbp
    jmp .Lzero_E_scalar
.Lzero_E_done:

    # k loop
    movq %rbx, %rcx        # cur_B_row = B
    xorq %r9, %r9          # k = 0
.Lloop_k1:
    cmpq %r9, %r14
    jge .Lend_k1

    # Load a = A[i][k] and broadcast
    vmovsd (%rdx, %r9, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Inner j loop (vectorized)
    xorq %rbp, %rbp
.Lloop_j1_vec:
    cmpq %rbp, %r13
    jge .Lend_j1_vec
    leaq 4(%rbp), %rax
    cmpq %rax, %r13
    jg .Lloop_j1_scalar
    vmovupd (%rcx, %rbp, 8), %ymm2
    vmovupd (%rsi, %rbp, 8), %ymm3
    vmulpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi, %rbp, 8)
    addq $4, %rbp
    jmp .Lloop_j1_vec
.Lloop_j1_scalar:
    cmpq %rbp, %r13
    jge .Lend_j1_vec
    vmovsd (%rcx, %rbp, 8), %xmm2
    vmovsd (%rsi, %rbp, 8), %xmm3
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rsi, %rbp, 8)
    incq %rbp
    jmp .Lloop_j1_scalar
.Lend_j1_vec:

    incq %r9
    leaq (%rcx, %r13, 8), %rcx   # cur_B_row += nj*8
    jmp .Lloop_k1
.Lend_k1:

    incq %r8
    leaq (%rsi, %r13, 8), %rsi   # cur_E_row += nj*8
    leaq (%rdx, %r14, 8), %rdx   # cur_A_row += nk*8
    jmp .Lloop_i1
.Lend_i1:

    # ---------------------------------------------------------
    # Second matmul: F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
    # ---------------------------------------------------------
    # Registers:
    #   r13 = nj, r14 = nm (loaded from stack), r15 = nl
    #   r9 = C (base), r10 = D (base), r8 = F (base)
    #   rax = cur_F_row, rbx = cur_C_row, rcx = cur_D_row
    #   rdx = i, rsi = k, rbp = j, rdi = temp
    movq 8(%rsp), %r14     # nm (reuse r14)

    movq %r8, %rax         # cur_F_row = F
    movq %r9, %rbx         # cur_C_row = C

    xorq %rdx, %rdx        # i = 0
.Lloop_i2:
    cmpq %rdx, %r13
    jge .Lend_i2

    # Zero row i of F (length nl)
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rbp, %rbp
    movq %r15, %rcx        # rcx = nl
    subq $4, %rcx          # rcx = nl-4
.Lzero_F_vec:
    cmpq %rbp, %rcx
    jg .Lzero_F_scalar
    vmovupd %ymm0, (%rax, %rbp, 8)
    addq $4, %rbp
    jmp .Lzero_F_vec
.Lzero_F_scalar:
    cmpq %rbp, %r15
    jge .Lzero_F_done
    vxorpd %xmm1, %xmm1, %xmm1
    vmovsd %xmm1, (%rax, %rbp, 8)
    incq %rbp
    jmp .Lzero_F_scalar
.Lzero_F_done:

    # k loop
    movq %r10, %rcx        # cur_D_row = D
    xorq %rsi, %rsi        # k = 0
.Lloop_k2:
    cmpq %rsi, %r14
    jge .Lend_k2

    vmovsd (%rbx, %rsi, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    xorq %rbp, %rbp
.Lloop_j2_vec:
    cmpq %rbp, %r15
    jge .Lend_j2_vec
    leaq 4(%rbp), %rdi     # use rdi as temporary (preserves r10 = D base)
    cmpq %rdi, %r15
    jg .Lloop_j2_scalar
    vmovupd (%rcx, %rbp, 8), %ymm2
    vmovupd (%rax, %rbp, 8), %ymm3
    vmulpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rax, %rbp, 8)
    addq $4, %rbp
    jmp .Lloop_j2_vec
.Lloop_j2_scalar:
    cmpq %rbp, %r15
    jge .Lend_j2_vec
    vmovsd (%rcx, %rbp, 8), %xmm2
    vmovsd (%rax, %rbp, 8), %xmm3
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rax, %rbp, 8)
    incq %rbp
    jmp .Lloop_j2_scalar
.Lend_j2_vec:

    incq %rsi
    leaq (%rcx, %r15, 8), %rcx   # cur_D_row += nl*8
    jmp .Lloop_k2
.Lend_k2:

    incq %rdx
    leaq (%rax, %r15, 8), %rax   # cur_F_row += nl*8
    leaq (%rbx, %r14, 8), %rbx   # cur_C_row += nm*8
    jmp .Lloop_i2
.Lend_i2:

    # ---------------------------------------------------------
    # Third matmul: G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
    # ---------------------------------------------------------
    # Registers:
    #   r12 = ni, r13 = nj, r15 = nl
    #   r11 = E (base), r8 = F (base), rdi = G (base)
    #   rax = cur_G_row, rbx = cur_E_row, rcx = cur_F_row
    #   rdx = i, rsi = k, rbp = j, rdi = temp
    movq %rdi, %rax        # cur_G_row = G
    movq %r11, %rbx        # cur_E_row = E

    xorq %rdx, %rdx        # i = 0
.Lloop_i3:
    cmpq %rdx, %r12
    jge .Lend_i3

    # Zero row i of G (length nl)
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rbp, %rbp
    movq %r15, %r10        # r10 = nl
    subq $4, %r10          # r10 = nl-4
.Lzero_G_vec:
    cmpq %rbp, %r10
    jg .Lzero_G_scalar
    vmovupd %ymm0, (%rax, %rbp, 8)
    addq $4, %rbp
    jmp .Lzero_G_vec
.Lzero_G_scalar:
    cmpq %rbp, %r15
    jge .Lzero_G_done
    vxorpd %xmm1, %xmm1, %xmm1
    vmovsd %xmm1, (%rax, %rbp, 8)
    incq %rbp
    jmp .Lzero_G_scalar
.Lzero_G_done:

    # k loop
    movq %r8, %rcx         # cur_F_row = F
    xorq %rsi, %rsi        # k = 0
.Lloop_k3:
    cmpq %rsi, %r13
    jge .Lend_k3

    vmovsd (%rbx, %rsi, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    xorq %rbp, %rbp
.Lloop_j3_vec:
    cmpq %rbp, %r15
    jge .Lend_j3_vec
    leaq 4(%rbp), %rdi
    cmpq %rdi, %r15
    jg .Lloop_j3_scalar
    vmovupd (%rcx, %rbp, 8), %ymm2
    vmovupd (%rax, %rbp, 8), %ymm3
    vmulpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rax, %rbp, 8)
    addq $4, %rbp
    jmp .Lloop_j3_vec
.Lloop_j3_scalar:
    cmpq %rbp, %r15
    jge .Lend_j3_vec
    vmovsd (%rcx, %rbp, 8), %xmm2
    vmovsd (%rax, %rbp, 8), %xmm3
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rax, %rbp, 8)
    incq %rbp
    jmp .Lloop_j3_scalar
.Lend_j3_vec:

    incq %rsi
    leaq (%rcx, %r15, 8), %rcx   # cur_F_row += nl*8
    jmp .Lloop_k3
.Lend_k3:

    incq %rdx
    leaq (%rax, %r15, 8), %rax   # cur_G_row += nl*8
    leaq (%rbx, %r13, 8), %rbx   # cur_E_row += nj*8
    jmp .Lloop_i3
.Lend_i3:

    # Epilogue: restore callee-saved registers
    popq %r9
    popq %r8
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size mm3, .-mm3
