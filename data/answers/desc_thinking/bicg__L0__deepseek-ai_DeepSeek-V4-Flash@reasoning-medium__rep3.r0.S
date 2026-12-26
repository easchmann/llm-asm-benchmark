    .text
    .globl bicg
    .type bicg, @function

bicg:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r13          # m
    movq %rsi, %r14          # n
    movq %rdx, %r15          # A row pointer
    movq %rcx, %rbx          # s
    movq %r8, %r12           # q
    movq %r9, %rbp           # p
    movq 56(%rsp), %r10      # r

    # Zero s[0..m-1]
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %r11, %r11
.Lzero_s:
    leaq 4(%r11), %rax
    cmpq %r13, %rax
    jg .Lzero_s_tail
    vmovupd %ymm0, (%rbx,%r11,8)
    addq $4, %r11
    jmp .Lzero_s
.Lzero_s_tail:
    cmpq %r13, %r11
    jge .Lzero_s_done
    vmovsd %xmm0, (%rbx,%r11,8)
    incq %r11
    jmp .Lzero_s_tail
.Lzero_s_done:

    xorq %r11, %r11          # i = 0
.Lrow_loop:
    cmpq %r14, %r11
    jge .Lbicg_done

    vmovsd (%r10,%r11,8), %xmm2    # r[i]
    vbroadcastsd %xmm2, %ymm1

    vxorpd %ymm0, %ymm0, %ymm0     # q[i] vector accumulator
    xorq %rdx, %rdx                # j = 0

.Lcol_loop:
    leaq 4(%rdx), %rax
    cmpq %r13, %rax
    jg .Lcol_tail

    vmovupd (%r15,%rdx,8), %ymm3   # A[i][j..j+3]
    vmovupd 0(%rbp,%rdx,8), %ymm4  # p[j..j+3]

    vmulpd %ymm4, %ymm3, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0

    vmulpd %ymm3, %ymm1, %ymm6
    vmovupd (%rbx,%rdx,8), %ymm7
    vaddpd %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%rbx,%rdx,8)

    addq $4, %rdx
    jmp .Lcol_loop

.Lcol_tail:
    # Reduce 4-lane dot accumulator to scalar
    vextractf128 $1, %ymm0, %xmm3
    vaddpd %xmm3, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Lcol_tail_loop:
    cmpq %r13, %rdx
    jge .Lcol_done

    vmovsd (%r15,%rdx,8), %xmm3    # A[j]
    vmulsd %xmm2, %xmm3, %xmm5     # r[i]*A[j]
    vmovsd (%rbx,%rdx,8), %xmm4    # s[j]
    vaddsd %xmm4, %xmm5, %xmm4
    vmovsd %xmm4, (%rbx,%rdx,8)    # s[j] += r[i]*A[j]

    vmovsd 0(%rbp,%rdx,8), %xmm5   # p[j]
    vmulsd %xmm3, %xmm5, %xmm3     # A[j]*p[j]
    vaddsd %xmm3, %xmm0, %xmm0     # q[i] += A[j]*p[j]

    incq %rdx
    jmp .Lcol_tail_loop

.Lcol_done:
    vmovsd %xmm0, (%r12,%r11,8)    # q[i] = dot product

    # A row pointer += m * 8
    movq %r13, %rax
    shlq $3, %rax
    addq %rax, %r15

    incq %r11
    jmp .Lrow_loop

.Lbicg_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
