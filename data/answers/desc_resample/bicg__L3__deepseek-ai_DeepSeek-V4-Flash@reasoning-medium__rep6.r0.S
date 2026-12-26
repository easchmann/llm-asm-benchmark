.text
.globl bicg
.type bicg, @function
bicg:
    # Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments
    movq %rdi, %r12          # m
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # s
    movq %r8, %rbx           # q
    movq %r9, %r10           # p
    movq 16(%rbp), %r11      # r

    # Initialize s to zeros
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %ecx, %ecx          # j = 0
.L_zero_s_loop:
    leaq 4(%rcx), %rsi
    cmpq %r12, %rsi
    jg .L_zero_s_rem
    vmovupd %ymm0, (%r15,%rcx,8)
    addq $4, %rcx
    jmp .L_zero_s_loop
.L_zero_s_rem:
    cmpq %r12, %rcx
    jge .L_zero_s_done
    movsd %xmm0, (%r15,%rcx,8)
    addq $1, %rcx
    jmp .L_zero_s_rem
.L_zero_s_done:

    # Main loop over i (rows)
    xorl %r8d, %r8d          # i = 0
.L_row_loop:
    cmpq %r13, %r8
    jae .L_done

    # A_row = A + i*m
    movq %r12, %rax
    imulq %r8, %rax
    leaq (%r14,%rax,8), %r9  # A_row

    # r_i = r[i]
    movsd (%r11,%r8,8), %xmm7

    # Set p and s pointers
    movq %r10, %rdx
    movq %r15, %rcx

    # Zero accumulators
    vxorpd %ymm1, %ymm1, %ymm1   # q accumulator (vector)
    vxorpd %xmm6, %xmm6, %xmm6   # scalar remainder accumulator

    # j = 0
    xorl %eax, %eax

.L_inner_loop:
    # Vector block for 4 doubles
    leaq 4(%rax), %rsi
    cmpq %r12, %rsi
    jg .L_inner_rem

    vmovupd (%r9,%rax,8), %ymm2   # a_vec
    vmovupd (%rdx,%rax,8), %ymm3   # p_vec
    vmulpd %ymm2, %ymm3, %ymm5
    vaddpd %ymm1, %ymm5, %ymm1    # acc_q += a*p

    vbroadcastsd %xmm7, %ymm4     # r_i broadcast
    vmovupd (%rcx,%rax,8), %ymm5  # s_vec
    vmulpd %ymm2, %ymm4, %ymm6    # a*r_i
    vaddpd %ymm5, %ymm6, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)

    addq $4, %rax
    jmp .L_inner_loop

.L_inner_rem:
    # Scalar remainder
    cmpq %r12, %rax
    jge .L_inner_done

    # accumulate q scalar
    movsd (%r9,%rax,8), %xmm0     # a
    movsd (%rdx,%rax,8), %xmm1     # p_j
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm6             # acc_scalar += a*p_j

    # update s[j]
    movsd (%r9,%rax,8), %xmm0     # a
    movsd (%rcx,%rax,8), %xmm1     # s_j
    mulsd %xmm7, %xmm0             # a*r_i
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rcx,%rax,8)

    addq $1, %rax
    jmp .L_inner_rem

.L_inner_done:
    # Reduce vector accumulator to scalar and combine with remainder
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm1, %xmm2, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd %xmm6, %xmm1, %xmm0
    movsd %xmm0, (%rbx,%r8,8)      # q[i]

    addq $1, %r8
    jmp .L_row_loop

.L_done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size bicg, .-bicg
.section .note.GNU-stack,"",@progbits
