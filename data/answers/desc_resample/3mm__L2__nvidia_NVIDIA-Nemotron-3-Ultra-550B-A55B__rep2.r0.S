.section .text
.globl mm3
.type mm3, @function

mm3:
    # Prologue: save callee-saved registers and set up frame pointer
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $24, %rsp            # space for saved E, F, G pointers

    # Save dimensions (first 5 args in registers, 6th in %r9)
    mov %rdi, %rbx           # ni
    mov %rsi, %r12           # nj
    mov %rdx, %r13           # nk
    mov %rcx, %r14           # nl
    mov %r8,  %r15           # nm

    # Save pointers E, F, G (E in %r9, F and G on stack)
    mov %r9, 0(%rsp)         # E
    mov 32(%rbp), %rax       # F (9th argument)
    mov %rax, 8(%rsp)        # F
    mov 56(%rbp), %rax       # G (12th argument)
    mov %rax, 16(%rsp)       # G

    # ------------------------------------------------------------------
    # Zero E (ni x nj)
    # ------------------------------------------------------------------
    mov 0(%rsp), %r10        # E pointer
    mov %rbx, %rax           # ni
    mul %r12                 # RAX = ni * nj
    mov %rax, %rcx
    shr $2, %rcx             # number of YMM stores
    vxorpd %ymm0, %ymm0, %ymm0
    test %rcx, %rcx
    jz 1f
1:  vmovupd %ymm0, (%r10)
    add $32, %r10
    dec %rcx
    jnz 1b
1:  mov %rax, %rcx
    and $3, %rcx             # remainder elements
    test %rcx, %rcx
    jz 1f
    vxorpd %xmm0, %xmm0, %xmm0
2:  vmovsd %xmm0, (%r10)
    add $8, %r10
    dec %rcx
    jnz 2b
1:

    # ------------------------------------------------------------------
    # Zero F (nj x nl)
    # ------------------------------------------------------------------
    mov 8(%rsp), %r10        # F pointer
    mov %r12, %rax           # nj
    mul %r14                 # RAX = nj * nl
    mov %rax, %rcx
    shr $2, %rcx
    vxorpd %ymm0, %ymm0, %ymm0
    test %rcx, %rcx
    jz 1f
1:  vmovupd %ymm0, (%r10)
    add $32, %r10
    dec %rcx
    jnz 1b
1:  mov %rax, %rcx
    and $3, %rcx
    test %rcx, %rcx
    jz 1f
    vxorpd %xmm0, %xmm0, %xmm0
2:  vmovsd %xmm0, (%r10)
    add $8, %r10
    dec %rcx
    jnz 2b
1:

    # ------------------------------------------------------------------
    # Zero G (ni x nl)
    # ------------------------------------------------------------------
    mov 16(%rsp), %r10       # G pointer
    mov %rbx, %rax           # ni
    mul %r14                 # RAX = ni * nl
    mov %rax, %rcx
    shr $2, %rcx
    vxorpd %ymm0, %ymm0, %ymm0
    test %rcx, %rcx
    jz 1f
1:  vmovupd %ymm0, (%r10)
    add $32, %r10
    dec %rcx
    jnz 1b
1:  mov %rax, %rcx
    and $3, %rcx
    test %rcx, %rcx
    jz 1f
    vxorpd %xmm0, %xmm0, %xmm0
2:  vmovsd %xmm0, (%r10)
    add $8, %r10
    dec %rcx
    jnz 2b
1:

    # ------------------------------------------------------------------
    # First multiplication: E = A * B
    #   A (ni x nk) at 16(%rbp), B (nk x nj) at 24(%rbp), E (ni x nj) at 0(%rsp)
    #   M = ni (RBX), K = nk (R13), N = nj (R12)
    # ------------------------------------------------------------------
    mov 24(%rbp), %r9        # B base (constant)
    mov 0(%rsp), %r10        # E base (constant)
    xor %r11, %r11           # i = 0
.L_i1:
    cmp %rbx, %r11
    jge .L_i1_end

    mov 16(%rbp), %r8        # A base (load each i)
    # A_row = A + i * nk * 8
    mov %r11, %rax
    mul %r13
    lea (%r8, %rax, 8), %rsi

    # E_row = E + i * nj * 8
    mov %r11, %rax
    mul %r12
    lea (%r10, %rax, 8), %rdi

    xor %rcx, %rcx           # k = 0
.L_k1:
    cmp %r13, %rcx
    jge .L_k1_end

    # broadcast A[i, k]
    vmovsd (%rsi, %rcx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # B_row = B + k * nj * 8
    mov %rcx, %rax
    mul %r12
    lea (%r9, %rax, 8), %r8

    xor %rdx, %rdx           # j = 0
.L_j1_vec:
    lea 4(%rdx), %rax
    cmp %r12, %rax
    jg .L_j1_vec_end

    vmovupd (%r8, %rdx, 8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rdi, %rdx, 8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi, %rdx, 8)

    add $4, %rdx
    jmp .L_j1_vec
.L_j1_vec_end:
.L_j1_scalar:
    cmp %r12, %rdx
    jge .L_j1_scalar_end
    vmovsd (%r8, %rdx, 8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdi, %rdx, 8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdi, %rdx, 8)
    inc %rdx
    jmp .L_j1_scalar
.L_j1_scalar_end:

    inc %rcx
    jmp .L_k1
.L_k1_end:

    inc %r11
    jmp .L_i1
.L_i1_end:

    # ------------------------------------------------------------------
    # Second multiplication: F = C * D
    #   C (nj x nm) at 40(%rbp), D (nm x nl) at 48(%rbp), F (nj x nl) at 8(%rsp)
    #   M = nj (R12), K = nm (R15), N = nl (R14)
    # ------------------------------------------------------------------
    mov 48(%rbp), %r9        # D base (constant)
    mov 8(%rsp), %r10        # F base (constant)
    xor %r11, %r11           # i = 0
.L_i2:
    cmp %r12, %r11
    jge .L_i2_end

    mov 40(%rbp), %r8        # C base (load each i)
    # C_row = C + i * nm * 8
    mov %r11, %rax
    mul %r15
    lea (%r8, %rax, 8), %rsi

    # F_row = F + i * nl * 8
    mov %r11, %rax
    mul %r14
    lea (%r10, %rax, 8), %rdi

    xor %rcx, %rcx           # k = 0
.L_k2:
    cmp %r15, %rcx
    jge .L_k2_end

    vmovsd (%rsi, %rcx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # D_row = D + k * nl * 8
    mov %rcx, %rax
    mul %r14
    lea (%r9, %rax, 8), %r8

    xor %rdx, %rdx           # j = 0
.L_j2_vec:
    lea 4(%rdx), %rax
    cmp %r14, %rax
    jg .L_j2_vec_end

    vmovupd (%r8, %rdx, 8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rdi, %rdx, 8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi, %rdx, 8)

    add $4, %rdx
    jmp .L_j2_vec
.L_j2_vec_end:
.L_j2_scalar:
    cmp %r14, %rdx
    jge .L_j2_scalar_end
    vmovsd (%r8, %rdx, 8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdi, %rdx, 8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdi, %rdx, 8)
    inc %rdx
    jmp .L_j2_scalar
.L_j2_scalar_end:

    inc %rcx
    jmp .L_k2
.L_k2_end:

    inc %r11
    jmp .L_i2
.L_i2_end:

    # ------------------------------------------------------------------
    # Third multiplication: G = E * F
    #   E (ni x nj) at 0(%rsp), F (nj x nl) at 8(%rsp), G (ni x nl) at 16(%rsp)
    #   M = ni (RBX), K = nj (R12), N = nl (R14)
    # ------------------------------------------------------------------
    mov 8(%rsp), %r9         # F base (constant)
    mov 16(%rsp), %r10       # G base (constant)
    xor %r11, %r11           # i = 0
.L_i3:
    cmp %rbx, %r11
    jge .L_i3_end

    mov 0(%rsp), %r8         # E base (load each i)
    # E_row = E + i * nj * 8
    mov %r11, %rax
    mul %r12
    lea (%r8, %rax, 8), %rsi

    # G_row = G + i * nl * 8
    mov %r11, %rax
    mul %r14
    lea (%r10, %rax, 8), %rdi

    xor %rcx, %rcx           # k = 0
.L_k3:
    cmp %r12, %rcx
    jge .L_k3_end

    vmovsd (%rsi, %rcx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # F_row = F + k * nl * 8
    mov %rcx, %rax
    mul %r14
    lea (%r9, %rax, 8), %r8

    xor %rdx, %rdx           # j = 0
.L_j3_vec:
    lea 4(%rdx), %rax
    cmp %r14, %rax
    jg .L_j3_vec_end

    vmovupd (%r8, %rdx, 8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rdi, %rdx, 8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi, %rdx, 8)

    add $4, %rdx
    jmp .L_j3_vec
.L_j3_vec_end:
.L_j3_scalar:
    cmp %r14, %rdx
    jge .L_j3_scalar_end
    vmovsd (%r8, %rdx, 8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdi, %rdx, 8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdi, %rdx, 8)
    inc %rdx
    jmp .L_j3_scalar
.L_j3_scalar_end:

    inc %rcx
    jmp .L_k3
.L_k3_end:

    inc %r11
    jmp .L_i3
.L_i3_end:

    # Epilogue
    add $24, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size mm3, .-mm3
