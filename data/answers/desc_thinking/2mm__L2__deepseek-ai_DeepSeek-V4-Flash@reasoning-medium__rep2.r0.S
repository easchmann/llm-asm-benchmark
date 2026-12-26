.globl mm2
mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $16, %rsp

    # Load arguments according to System V
    # ni = rdi, nj = rsi, nk = rdx, nl = rcx
    # alpha = xmm0, beta = xmm1
    # tmp = [rbp+16], A = [rbp+24], B = [rbp+32], C = [rbp+40], D = [rbp+48]

    movq %rdi, %rbx              # ni
    movq %rsi, %r13              # nj
    movq %rdx, %r14              # nk
    movq %rcx, %r15              # nl

    vmovsd %xmm0, %xmm8          # alpha
    vmovsd %xmm1, %xmm9          # beta

    movq 16(%rbp), %r8           # tmp
    movq 24(%rbp), %r9           # A
    movq 32(%rbp), %r10          # B
    movq 40(%rbp), %r11          # C
    movq 48(%rbp), %r12          # D
    movq %r11, -8(%rbp)          # save C
    movq %r12, -16(%rbp)         # save D

    # ------------------------------------------------------------
    # Zero out tmp (ni x nj)
    # ------------------------------------------------------------
    movq %r8, %rcx               # ptr = tmp
    xorl %edi, %edi              # i = 0
.zero_i:
    cmpq %rbx, %rdi
    jge .zero_done
    xorl %esi, %esi              # j = 0
.zero_j_vec:
    cmpq %r13, %rsi
    jge .zero_j_tail
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rsi,8)
    addq $4, %rsi
    jmp .zero_j_vec
.zero_j_tail:
    cmpq %r13, %rsi
    jge .zero_i_next
    movq $0, (%rcx,%rsi,8)
    incq %rsi
    jmp .zero_j_tail
.zero_i_next:
    imulq $8, %r13, %rax
    addq %rax, %rcx
    incq %rdi
    jmp .zero_i
.zero_done:

    # ------------------------------------------------------------
    # First multiplication:  tmp = alpha * A * B
    # ------------------------------------------------------------
    xorl %edi, %edi              # i = 0
.L1_i:
    cmpq %rbx, %rdi
    jge .L1_done

    # row_tmp = tmp + i*nj
    movq %rdi, %rax
    imulq %r13, %rax
    leaq (%r8,%rax,8), %r12

    # row_A = A + i*nk
    movq %rdi, %rax
    imulq %r14, %rax
    leaq (%r9,%rax,8), %r11

    xorl %esi, %esi              # k = 0
.L1_k:
    cmpq %r14, %rsi
    jge .L1_i_next

    # scalar a = alpha * A[i][k]
    movsd (%r11,%rsi,8), %xmm0
    mulsd %xmm8, %xmm0
    vbroadcastsd %xmm0, %ymm0

    # row_B = B + k*nj
    movq %rsi, %rax
    imulq %r13, %rax
    leaq (%r10,%rax,8), %rdx

    xorl %ebp, %ebp              # j = 0
.L1_j_vec:
    cmpq %r13, %rbp
    jge .L1_j_tail
    vmovupd (%rdx,%rbp,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r12,%rbp,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm2
    vmovupd %ymm2, (%r12,%rbp,8)
    addq $4, %rbp
    jmp .L1_j_vec

.L1_j_tail:
    cmpq %r13, %rbp
    jge .L1_k_next
    movsd (%rdx,%rbp,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%r12,%rbp,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r12,%rbp,8)
    incq %rbp
    jmp .L1_j_tail

.L1_k_next:
    incq %rsi
    jmp .L1_k

.L1_i_next:
    incq %rdi
    jmp .L1_i

.L1_done:

    # ------------------------------------------------------------
    # Second multiplication:  D = tmp * C + beta * D_orig
    # ------------------------------------------------------------
    movq -16(%rbp), %r12         # D base
    movq -8(%rbp), %r11          # C base

    xorl %edi, %edi              # i = 0
.L2_i:
    cmpq %rbx, %rdi
    jge .L2_done

    # row_tmp = tmp + i*nj
    movq %rdi, %rax
    imulq %r13, %rax
    leaq (%r8,%rax,8), %r14

    # row_D = D + i*nl
    movq %rdi, %rax
    imulq %r15, %rax
    leaq (%r12,%rax,8), %rbp

    xorl %esi, %esi              # j = 0
.L2_j_vec:
    cmpq %r15, %rsi
    jge .L2_j_tail

    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0
    xorl %edx, %edx              # k = 0
.L2_k_vec:
    cmpq %r13, %rdx
    jge .L2_k_vec_done

    movsd (%r14,%rdx,8), %xmm1   # t = tmp[row_tmp + k]
    vbroadcastsd %xmm1, %ymm1

    # address = C + (k*nl + j) * 8
    movq %rdx, %rax
    imulq %r15, %rax
    addq %rsi, %rax
    vmovupd (%r11,%rax,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    incq %rdx
    jmp .L2_k_vec

.L2_k_vec_done:
    vmovupd (%rbp,%rsi,8), %ymm3
    vbroadcastsd %xmm9, %ymm4
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%rbp,%rsi,8)

    addq $4, %rsi
    jmp .L2_j_vec

.L2_j_tail:
    cmpq %r15, %rsi
    jge .L2_i_next

    vxorpd %xmm0, %xmm0, %xmm0   # sum = 0
    xorl %edx, %edx              # k = 0
.L2_k_scalar:
    cmpq %r13, %rdx
    jge .L2_k_scalar_done
    movsd (%r14,%rdx,8), %xmm1   # t
    movq %rdx, %rax
    imulq %r15, %rax
    addq %rsi, %rax
    movsd (%r11,%rax,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %rdx
    jmp .L2_k_scalar

.L2_k_scalar_done:
    movsd (%rbp,%rsi,8), %xmm3
    mulsd %xmm9, %xmm3
    addsd %xmm0, %xmm3
    movsd %xmm3, (%rbp,%rsi,8)

    incq %rsi
    jmp .L2_j_tail

.L2_i_next:
    incq %rdi
    jmp .L2_i

.L2_done:

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
