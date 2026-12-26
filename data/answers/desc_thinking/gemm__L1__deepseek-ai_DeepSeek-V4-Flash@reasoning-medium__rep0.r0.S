    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $32, %rsp

    # store alpha and beta on stack
    movsd %xmm0, 0(%rsp)   # alpha
    movsd %xmm1, 8(%rsp)   # beta

    # move arguments to callee-saved registers for later use
    movq %rdi, %r12        # ni
    movq %rsi, %r13        # nj
    movq %rdx, %r14        # nk
    movq %rcx, %r15        # C
    movq %r8, %rbx         # A
    movq %r9, %rbp         # B

    # broadcast beta for vector scaling
    vbroadcastsd 8(%rsp), %ymm2

    # i loop
    xorl %r8d, %r8d        # i = 0
.Li_loop:
    cmpq %r12, %r8
    jge .Li_end

    # C_row = C + i*nj
    movq %r8, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %rcx

    # A_row = A + i*nk
    movq %r8, %rax
    imulq %r14, %rax
    leaq (%rbx,%rax,8), %r10

    # scale C_row by beta
    xorl %r11d, %r11d     # j = 0
.Lscale_loop:
    cmpq %r13, %r11
    jge .Lscale_done

    # vector if j+4 <= nj
    leaq 4(%r11), %rax
    cmpq %rax, %r13
    jge .Lscale_vec

    # scalar scaling
    movsd (%rcx,%r11,8), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, (%rcx,%r11,8)
    incq %r11
    jmp .Lscale_loop

.Lscale_vec:
    vmovupd (%rcx,%r11,8), %ymm0
    vmulpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r11,8)
    addq $4, %r11
    jmp .Lscale_loop

.Lscale_done:

    # k loop
    xorl %edx, %edx       # k = 0
.Lk_loop:
    cmpq %r14, %rdx
    jge .Lk_end

    # a = alpha * A_row[k]
    movsd (%r10,%rdx,8), %xmm0
    mulsd 0(%rsp), %xmm0
    movsd %xmm0, 16(%rsp)          # store a
    vbroadcastsd 16(%rsp), %ymm7   # broadcast a

    # B_row = B + k*nj
    movq %rdx, %rax
    imulq %r13, %rax
    leaq (%rbp,%rax,8), %r9

    # j loop
    xorl %r11d, %r11d     # j = 0
.Lj_loop:
    cmpq %r13, %r11
    jge .Lj_done

    # vector if j+4 <= nj
    leaq 4(%r11), %rax
    cmpq %rax, %r13
    jge .Lj_vec

    # scalar: C[j] += a * B[j]
    movsd (%rcx,%r11,8), %xmm0     # C[j]
    movsd (%r9,%r11,8), %xmm1      # B[j]
    mulsd 16(%rsp), %xmm1          # a * B[j]
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rcx,%r11,8)
    incq %r11
    jmp .Lj_loop

.Lj_vec:
    vmovupd (%rcx,%r11,8), %ymm0   # C[j..j+3]
    vmovupd (%r9,%r11,8), %ymm1    # B[j..j+3]
    vmulpd %ymm7, %ymm1, %ymm3     # a * B
    vaddpd %ymm3, %ymm0, %ymm0     # C + a*B
    vmovupd %ymm0, (%rcx,%r11,8)
    addq $4, %r11
    jmp .Lj_loop

.Lj_done:
    incq %rdx
    jmp .Lk_loop

.Lk_end:
    incq %r8
    jmp .Li_loop

.Li_end:
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
