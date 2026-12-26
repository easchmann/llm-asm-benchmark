.globl mm3
.type mm3, @function
mm3:
    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Load stack arguments (7th to 12th) - now at offsets from current RSP
    mov 56(%rsp), %r10      # A
    mov 64(%rsp), %r11      # B
    mov 72(%rsp), %r12      # F
    mov 80(%rsp), %r13      # C
    mov 88(%rsp), %r14      # D
    mov 96(%rsp), %r15      # G

    # Register arguments (1st to 6th):
    # RDI = ni, RSI = nj, RDX = nk, RCX = nl, R8 = nm, R9 = E

    # Allocate local stack space (96 bytes) for base pointers and strides
    sub $96, %rsp

    # Store base pointers in local frame
    mov %r10, 0(%rsp)       # A
    mov %r11, 8(%rsp)       # B
    mov %r13, 16(%rsp)      # C
    mov %r14, 24(%rsp)      # D
    mov %r9,  32(%rsp)      # E
    mov %r12, 40(%rsp)      # F
    mov %r15, 48(%rsp)      # G

    # Compute and store strides (multiply by 8)
    mov %rdx, %rax
    shl $3, %rax
    mov %rax, 56(%rsp)      # nk8
    mov %rsi, %rax
    shl $3, %rax
    mov %rax, 64(%rsp)      # nj8
    mov %rcx, %rax
    shl $3, %rax
    mov %rax, 72(%rsp)      # nl8
    mov %r8,  %rax
    shl $3, %rax
    mov %rax, 80(%rsp)      # nm8

    # ============================================================
    # First multiplication: E = A * B   (A: ni x nk, B: nk x nj)
    # ============================================================
    mov 64(%rsp), %r15          # nj8
    mov %rsi, %r10              # nj
    and $-4, %r10
    shl $3, %r10                # vector_limit = (nj & ~3) * 8

    mov 0(%rsp), %r12           # row_A = A
    mov 32(%rsp), %r14          # row_E = E

    xor %rbx, %rbx              # i = 0
.L_i1:
    cmp %rdi, %rbx              # ni
    jge .L_i1_end

    # Zero row_E
    vxorpd %ymm3, %ymm3, %ymm3
    xor %rax, %rax              # offset = 0
.L_zero1_vec:
    cmp %r10, %rax
    jge .L_zero1_vec_end
    vmovupd %ymm3, (%r14, %rax)
    add $32, %rax
    jmp .L_zero1_vec
.L_zero1_vec_end:
    cmp %r15, %rax
    jge .L_zero1_done
.L_zero1_scalar:
    vmovsd %xmm3, (%r14, %rax)
    add $8, %rax
    cmp %r15, %rax
    jl .L_zero1_scalar
.L_zero1_done:

    # k loop
    mov 8(%rsp), %r13           # row_B = B
    xor %rbp, %rbp              # k = 0
.L_k1:
    cmp %rdx, %rbp              # nk
    jge .L_k1_end

    vmovsd (%r12), %xmm0        # load a
    vbroadcastsd %xmm0, %ymm0   # broadcast a

    xor %rax, %rax              # offset = 0
.L_j1_vec:
    cmp %r10, %rax
    jge .L_j1_vec_end
    vmovupd (%r13, %rax), %ymm1     # load B
    vmovupd (%r14, %rax), %ymm2     # load E
    vmulpd %ymm1, %ymm0, %ymm1      # a * B
    vaddpd %ymm1, %ymm2, %ymm2      # E + a*B
    vmovupd %ymm2, (%r14, %rax)     # store E
    add $32, %rax
    jmp .L_j1_vec
.L_j1_vec_end:
    cmp %r15, %rax
    jge .L_j1_done
.L_j1_scalar:
    vmovsd (%r13, %rax), %xmm1
    vmovsd (%r14, %rax), %xmm2
    vmulsd %xmm1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r14, %rax)
    add $8, %rax
    cmp %r15, %rax
    jl .L_j1_scalar
.L_j1_done:

    add $8, %r12                # row_A += 8
    add %r15, %r13              # row_B += nj8
    inc %rbp
    jmp .L_k1
.L_k1_end:

    add %r15, %r14              # row_E += nj8
    inc %rbx
    jmp .L_i1
.L_i1_end:

    # ============================================================
    # Second multiplication: F = C * D   (C: nj x nm, D: nm x nl)
    # ============================================================
    mov 72(%rsp), %r15          # nl8
    mov %rcx, %r10              # nl
    and $-4, %r10
    shl $3, %r10                # vector_limit = (nl & ~3) * 8

    mov 16(%rsp), %r12          # row_C = C
    mov 40(%rsp), %r14          # row_F = F

    xor %rbx, %rbx              # i = 0
.L_i2:
    cmp %rsi, %rbx              # nj
    jge .L_i2_end

    # Zero row_F
    vxorpd %ymm3, %ymm3, %ymm3
    xor %rax, %rax
.L_zero2_vec:
    cmp %r10, %rax
    jge .L_zero2_vec_end
    vmovupd %ymm3, (%r14, %rax)
    add $32, %rax
    jmp .L_zero2_vec
.L_zero2_vec_end:
    cmp %r15, %rax
    jge .L_zero2_done
.L_zero2_scalar:
    vmovsd %xmm3, (%r14, %rax)
    add $8, %rax
    cmp %r15, %rax
    jl .L_zero2_scalar
.L_zero2_done:

    # k loop
    mov 24(%rsp), %r13          # row_D = D
    xor %rbp, %rbp              # k = 0
.L_k2:
    cmp %r8, %rbp               # nm
    jge .L_k2_end

    vmovsd (%r12), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xor %rax, %rax
.L_j2_vec:
    cmp %r10, %rax
    jge .L_j2_vec_end
    vmovupd (%r13, %rax), %ymm1     # load D
    vmovupd (%r14, %rax), %ymm2     # load F
    vmulpd %ymm1, %ymm0, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r14, %rax)
    add $32, %rax
    jmp .L_j2_vec
.L_j2_vec_end:
    cmp %r15, %rax
    jge .L_j2_done
.L_j2_scalar:
    vmovsd (%r13, %rax), %xmm1
    vmovsd (%r14, %rax), %xmm2
    vmulsd %xmm1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r14, %rax)
    add $8, %rax
    cmp %r15, %rax
    jl .L_j2_scalar
.L_j2_done:

    add $8, %r12                # row_C += 8
    add %r15, %r13              # row_D += nl8
    inc %rbp
    jmp .L_k2
.L_k2_end:

    add %r15, %r14              # row_F += nl8
    inc %rbx
    jmp .L_i2
.L_i2_end:

    # ============================================================
    # Third multiplication: G = E * F   (E: ni x nj, F: nj x nl)
    # ============================================================
    mov 72(%rsp), %r15          # nl8
    mov %rcx, %r10              # nl
    and $-4, %r10
    shl $3, %r10                # vector_limit = (nl & ~3) * 8

    mov 32(%rsp), %r12          # row_E = E
    mov 48(%rsp), %r14          # row_G = G

    xor %rbx, %rbx              # i = 0
.L_i3:
    cmp %rdi, %rbx              # ni
    jge .L_i3_end

    # Zero row_G
    vxorpd %ymm3, %ymm3, %ymm3
    xor %rax, %rax
.L_zero3_vec:
    cmp %r10, %rax
    jge .L_zero3_vec_end
    vmovupd %ymm3, (%r14, %rax)
    add $32, %rax
    jmp .L_zero3_vec
.L_zero3_vec_end:
    cmp %r15, %rax
    jge .L_zero3_done
.L_zero3_scalar:
    vmovsd %xmm3, (%r14, %rax)
    add $8, %rax
    cmp %r15, %rax
    jl .L_zero3_scalar
.L_zero3_done:

    # k loop
    mov 40(%rsp), %r13          # row_F = F
    xor %rbp, %rbp              # k = 0
.L_k3:
    cmp %rsi, %rbp              # nj
    jge .L_k3_end

    vmovsd (%r12), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xor %rax, %rax
.L_j3_vec:
    cmp %r10, %rax
    jge .L_j3_vec_end
    vmovupd (%r13, %rax), %ymm1     # load F
    vmovupd (%r14, %rax), %ymm2     # load G
    vmulpd %ymm1, %ymm0, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r14, %rax)
    add $32, %rax
    jmp .L_j3_vec
.L_j3_vec_end:
    cmp %r15, %rax
    jge .L_j3_done
.L_j3_scalar:
    vmovsd (%r13, %rax), %xmm1
    vmovsd (%r14, %rax), %xmm2
    vmulsd %xmm1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r14, %rax)
    add $8, %rax
    cmp %r15, %rax
    jl .L_j3_scalar
.L_j3_done:

    add $8, %r12                # row_E += 8
    add %r15, %r13              # row_F += nl8
    inc %rbp
    jmp .L_k3
.L_k3_end:

    add %r15, %r14              # row_G += nl8
    inc %rbx
    jmp .L_i3
.L_i3_end:

    # ============================================================
    # Epilogue
    # ============================================================
    add $96, %rsp               # deallocate local frame

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp

    ret
.size mm3, .-mm3
