.globl gemm
.text
gemm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %rbx      # ni
    movq %rsi, %r12      # nj
    movq %rdx, %r13      # nk
    movq %rcx, %r14      # C row pointer (current row)
    movq %r8,  %r15      # A row pointer (current row)
    movq %r9,  %rbp      # B base pointer

    vmovapd %xmm0, %xmm2  # alpha (scalar)
    vmovapd %xmm1, %xmm3  # beta  (scalar)
    vbroadcastsd %xmm3, %ymm4   # beta broadcast to 4 lanes

    xorq %rax, %rax        # i = 0
.Li_loop:
    cmpq %rbx, %rax
    jge .Ldone

    # ---- scale C row (C[i][*]) by beta ----
    xorq %r10, %r10        # j = 0
    movq %r12, %r9
    andq $-4, %r9           # vectorizable limit = nj & ~3
.Lbeta_vec:
    cmpq %r9, %r10
    jge .Lbeta_rem
    leaq (%r14,%r10,8), %rcx
    vmovupd (%rcx), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx)
    addq $4, %r10
    jmp .Lbeta_vec
.Lbeta_rem:
    cmpq %r12, %r10
    jge .Lbeta_done
    leaq (%r14,%r10,8), %rcx
    vmovsd (%rcx), %xmm5
    vmulsd %xmm3, %xmm5, %xmm5
    vmovsd %xmm5, (%rcx)
    incq %r10
    jmp .Lbeta_rem
.Lbeta_done:

    # ---- accumulate alpha * A[i][k] * B[k][*] into C[i][*] ----
    xorq %r11, %r11        # k = 0
.Lk_loop:
    cmpq %r13, %r11
    jge .Lk_done

    leaq (%r15,%r11,8), %rcx
    vmovsd (%rcx), %xmm6
    vmulsd %xmm2, %xmm6, %xmm6     # a_val = A[i][k] * alpha
    vbroadcastsd %xmm6, %ymm6

    # rowB = B + k*nj*8
    movq %r11, %rdx
    imulq %r12, %rdx
    leaq (%rbp,%rdx,8), %rdi       # rdi = pointer to B[k][0]

    xorq %r10, %r10        # j = 0
    movq %r12, %r9
    andq $-4, %r9
.Lj_vec:
    cmpq %r9, %r10
    jge .Lj_rem
    leaq (%rdi,%r10,8), %rsi
    vmovupd (%rsi), %ymm7
    vmulpd %ymm6, %ymm7, %ymm7
    leaq (%r14,%r10,8), %rcx
    vmovupd (%rcx), %ymm8
    vaddpd %ymm8, %ymm7, %ymm8
    vmovupd %ymm8, (%rcx)
    addq $4, %r10
    jmp .Lj_vec
.Lj_rem:
    cmpq %r12, %r10
    jge .Lj_done
    leaq (%rdi,%r10,8), %rsi
    vmovsd (%rsi), %xmm7
    vmulsd %xmm6, %xmm7, %xmm7
    leaq (%r14,%r10,8), %rcx
    vmovsd (%rcx), %xmm8
    vaddsd %xmm7, %xmm8, %xmm8
    vmovsd %xmm8, (%rcx)
    incq %r10
    jmp .Lj_rem
.Lj_done:

    incq %r11
    jmp .Lk_loop
.Lk_done:

    # advance to next row
    leaq (%r14,%r12,8), %r14      # C row += nj*8
    leaq (%r15,%r13,8), %r15      # A row += nk*8
    incq %rax
    jmp .Li_loop

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
