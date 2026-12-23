.text
.globl mm2
mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Preserve alpha and beta
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7

    # Integer arguments
    movq %rdi, %r13    # ni
    movq %rsi, %r14    # nj
    movq %rdx, %r15    # nk
    movq %rcx, %rbx    # nl

    # Pointers
    movq %r8, %r12     # tmp
    movq 16(%rbp), %rdi    # B
    movq 24(%rbp), %rsi    # C
    movq 32(%rbp), %rdx    # D
    movq %r9, %rcx         # A

    # ---------- First multiplication: tmp = alpha * A * B ----------
    xorl %r8d, %r8d   # i = 0
.L1_i:
    cmpq %r13, %r8
    jge .L1_end_i

    # tmp_row = tmp + i*nj*8
    movq %r14, %rax
    imulq %r8, %rax
    shlq $3, %rax
    movq %r12, %r9
    addq %rax, %r9

    # A_row = A + i*nk*8
    movq %r15, %rax
    imulq %r8, %rax
    shlq $3, %rax
    movq %rcx, %r10
    addq %rax, %r10

    # Zero tmp_row
    xorl %r11d, %r11d  # j = 0
.L1_zero_j:
    leaq 4(%r11), %rax
    cmpq %r14, %rax
    jg .L1_zero_tail
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%r11,8)
    addq $4, %r11
    jmp .L1_zero_j
.L1_zero_tail:
    cmpq %r14, %r11
    jge .L1_zero_done
    movq $0, (%r9,%r11,8)
    incq %r11
    jmp .L1_zero_tail
.L1_zero_done:

    # k loop
    xorl %r11d, %r11d  # k = 0
.L1_k:
    cmpq %r15, %r11
    jge .L1_end_k

    # scalar = alpha * A[i][k]
    movsd (%r10,%r11,8), %xmm0
    mulsd %xmm6, %xmm0
    vbroadcastsd %xmm0, %ymm2

    # B_row = B + k*nj*8
    movq %r14, %rax
    imulq %r11, %rax
    shlq $3, %rax
    movq %rdi, %rsi
    addq %rax, %rsi

    # j loop in chunks of 4
    xorl %edx, %edx   # j = 0
.L1_j:
    leaq 4(%rdx), %rax
    cmpq %r14, %rax
    jg .L1_j_tail
    vmovupd (%rsi,%rdx,8), %ymm0
    vmovupd (%r9,%rdx,8), %ymm1
    vfmadd231pd %ymm0, %ymm2, %ymm1
    vmovupd %ymm1, (%r9,%rdx,8)
    addq $4, %rdx
    jmp .L1_j
.L1_j_tail:
    cmpq %r14, %rdx
    jge .L1_j_done
    movsd (%r9,%rdx,8), %xmm0
    movsd (%rsi,%rdx,8), %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r9,%rdx,8)
    incq %rdx
    jmp .L1_j_tail
.L1_j_done:

    incq %r11
    jmp .L1_k
.L1_end_k:

    incq %r8
    jmp .L1_i
.L1_end_i:

    # ---------- Second multiplication: D = beta*D + tmp*C ----------
    movq 24(%rbp), %rsi   # C
    movq 32(%rbp), %rdx   # D

    xorl %r8d, %r8d   # i = 0
.L2_i:
    cmpq %r13, %r8
    jge .L2_end_i

    # D_row = D + i*nl*8
    movq %rbx, %rax
    imulq %r8, %rax
    shlq $3, %rax
    movq %rdx, %r9
    addq %rax, %r9

    # Scale D_row by beta
    xorl %edi, %edi   # j = 0
.L2_scale_j:
    cmpq %rbx, %rdi
    jge .L2_scale_done
    leaq 4(%rdi), %rax
    cmpq %rbx, %rax
    jg .L2_scale_tail
    vmovupd (%r9,%rdi,8), %ymm0
    vbroadcastsd %xmm7, %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rdi,8)
    addq $4, %rdi
    jmp .L2_scale_j
.L2_scale_tail:
    movsd (%r9,%rdi,8), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%r9,%rdi,8)
    incq %rdi
    jmp .L2_scale_j
.L2_scale_done:

    # tmp_row = tmp + i*nj*8
    movq %r14, %rax
    imulq %r8, %rax
    shlq $3, %rax
    movq %r12, %r10
    addq %rax, %r10

    # k loop
    xorl %r11d, %r11d   # k = 0
.L2_k:
    cmpq %r14, %r11
    jge .L2_end_k

    # scalar = tmp[i][k]
    movsd (%r10,%r11,8), %xmm0
    vbroadcastsd %xmm0, %ymm2

    # C_row = C + k*nl*8
    movq %rbx, %rax
    imulq %r11, %rax
    shlq $3, %rax
    movq %rsi, %rcx
    addq %rax, %rcx

    # j loop
    xorl %edi, %edi   # j = 0
.L2_j:
    leaq 4(%rdi), %rax
    cmpq %rbx, %rax
    jg .L2_j_tail
    vmovupd (%rcx,%rdi,8), %ymm0
    vmovupd (%r9,%rdi,8), %ymm1
    vfmadd231pd %ymm0, %ymm2, %ymm1
    vmovupd %ymm1, (%r9,%rdi,8)
    addq $4, %rdi
    jmp .L2_j
.L2_j_tail:
    cmpq %rbx, %rdi
    jge .L2_j_done
    movsd (%r9,%rdi,8), %xmm0
    movsd (%rcx,%rdi,8), %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r9,%rdi,8)
    incq %rdi
    jmp .L2_j_tail
.L2_j_done:

    incq %r11
    jmp .L2_k
.L2_end_k:

    incq %r8
    jmp .L2_i
.L2_end_i:

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
