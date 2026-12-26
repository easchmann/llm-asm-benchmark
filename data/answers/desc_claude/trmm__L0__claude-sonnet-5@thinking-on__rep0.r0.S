    .text
    .globl trmm
    .type trmm, @function
trmm:
    # Arguments (SysV AMD64):
    #   rdi = m
    #   rsi = n
    #   xmm0 = alpha
    #   rdx = A
    #   rcx = B

    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %r12        # r12 = m
    movq  %rsi, %r13        # r13 = n
    movq  %rdx, %r14        # r14 = A
    movq  %rcx, %r15        # r15 = B

    leaq  (,%r13,8), %rbx   # rbx = n*8  (B row stride in bytes)
    leaq  (,%r12,8), %rbp   # rbp = m*8  (A row stride in bytes)

    movq  %r13, %r11
    andq  $-4, %r11         # r11 = n rounded down to multiple of 4 (elements)

    vbroadcastsd %xmm0, %ymm15   # ymm15 = alpha broadcast

    xorq  %r8, %r8          # i = 0
.Li_loop:
    cmpq  %r12, %r8
    jge   .Ldone

    # row_i_ptr = B + i*n*8   -> kept in rax for the whole i-iteration
    movq  %r8, %rax
    imulq %rbx, %rax
    addq  %r15, %rax

    leaq  1(%r8), %r9        # k = i + 1
.Lk_loop:
    cmpq  %r12, %r9
    jge   .Lk_done

    # scalar = A[k*m + i]  -> address = A + k*(m*8) + i*8
    movq  %r9, %rdx
    imulq %rbp, %rdx
    addq  %r14, %rdx
    movq  %r8, %rsi
    shlq  $3, %rsi
    addq  %rsi, %rdx
    vmovsd (%rdx), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # row_k_ptr = B + k*n*8
    movq  %r9, %rcx
    imulq %rbx, %rcx
    addq  %r15, %rcx

    xorq  %r10, %r10         # j = 0
.Lj_vec:
    cmpq  %r11, %r10
    jge   .Lj_vec_done
    vmovupd (%rax,%r10,8), %ymm2
    vmovupd (%rcx,%r10,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rax,%r10,8)
    addq  $4, %r10
    jmp   .Lj_vec
.Lj_vec_done:
.Lj_tail:
    cmpq  %r13, %r10
    jge   .Lj_tail_done
    vmovsd (%rax,%r10,8), %xmm2
    vmovsd (%rcx,%r10,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rax,%r10,8)
    incq  %r10
    jmp   .Lj_tail
.Lj_tail_done:

    incq  %r9
    jmp   .Lk_loop
.Lk_done:

    # B[i][*] *= alpha
    xorq  %r10, %r10
.Lmul_vec:
    cmpq  %r11, %r10
    jge   .Lmul_vec_done
    vmovupd (%rax,%r10,8), %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vmovupd %ymm2, (%rax,%r10,8)
    addq  $4, %r10
    jmp   .Lmul_vec
.Lmul_vec_done:
.Lmul_tail:
    cmpq  %r13, %r10
    jge   .Lmul_tail_done
    vmovsd (%rax,%r10,8), %xmm2
    vmulsd %xmm15, %xmm2, %xmm2
    vmovsd %xmm2, (%rax,%r10,8)
    incq  %r10
    jmp   .Lmul_tail
.Lmul_tail_done:

    incq  %r8
    jmp   .Li_loop

.Ldone:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret
    .size trmm, .-trmm
