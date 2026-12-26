        .text
        .globl  gemver
        .type   gemver, @function
        .p2align 4
gemver:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    48(%rsp), %r10          # w
        movq    56(%rsp), %r11          # x
        movq    64(%rsp), %rbx          # y
        movq    72(%rsp), %r12          # z

        movq    %rdi, %r15
        andq    $-4, %r15               # number of columns in vector part

        # A[i][j] += u1[i] * v1[j] + u2[i] * v2[j]
        movq    %rsi, %r13
        xorl    %r14d, %r14d
.LA_row:
        cmpq    %rdi, %r14
        jge     .LX_setup

        vbroadcastsd (%rdx,%r14,8), %ymm2
        vbroadcastsd (%r8,%r14,8), %ymm3
        xorl    %eax, %eax

.LA_vec:
        cmpq    %r15, %rax
        jge     .LA_tail

        vmovupd (%r13,%rax,8), %ymm4
        vmulpd  (%rcx,%rax,8), %ymm2, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmulpd  (%r9,%rax,8), %ymm3, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r13,%rax,8)

        addq    $4, %rax
        jmp     .LA_vec

.LA_tail:
        cmpq    %rdi, %rax
        jge     .LA_next

        vmovsd  (%r13,%rax,8), %xmm4
        vmulsd  (%rcx,%rax,8), %xmm2, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmulsd  (%r9,%rax,8), %xmm3, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%rax,8)

        incq    %rax
        jmp     .LA_tail

.LA_next:
        leaq    (%r13,%rdi,8), %r13
        incq    %r14
        jmp     .LA_row

        # x[c] += beta * y[r] * A[r][c], accumulating over rows r
.LX_setup:
        movq    %rsi, %r13
        xorl    %r14d, %r14d

.LX_row:
        cmpq    %rdi, %r14
        jge     .LZ_setup

        vmovsd  (%rbx,%r14,8), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vbroadcastsd %xmm2, %ymm2
        xorl    %eax, %eax

.LX_vec:
        cmpq    %r15, %rax
        jge     .LX_tail

        vmovupd (%r11,%rax,8), %ymm4
        vmulpd  (%r13,%rax,8), %ymm2, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r11,%rax,8)

        addq    $4, %rax
        jmp     .LX_vec

.LX_tail:
        cmpq    %rdi, %rax
        jge     .LX_next

        vmovsd  (%r11,%rax,8), %xmm4
        vmulsd  (%r13,%rax,8), %xmm2, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r11,%rax,8)

        incq    %rax
        jmp     .LX_tail

.LX_next:
        leaq    (%r13,%rdi,8), %r13
        incq    %r14
        jmp     .LX_row

        # x += z
.LZ_setup:
        xorl    %eax, %eax

.LZ_vec:
        cmpq    %r15, %rax
        jge     .LZ_tail

        vmovupd (%r11,%rax,8), %ymm2
        vaddpd  (%r12,%rax,8), %ymm2, %ymm2
        vmovupd %ymm2, (%r11,%rax,8)

        addq    $4, %rax
        jmp     .LZ_vec

.LZ_tail:
        cmpq    %rdi, %rax
        jge     .LW_setup

        vmovsd  (%r11,%rax,8), %xmm2
        vaddsd  (%r12,%rax,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r11,%rax,8)

        incq    %rax
        jmp     .LZ_tail

        # w[i] += alpha * dot(A[i][:], x)
.LW_setup:
        movq    %rsi, %r13
        xorl    %r14d, %r14d

.LW_row:
        cmpq    %rdi, %r14
        jge     .Ldone

        vxorpd  %ymm2, %ymm2, %ymm2
        xorl    %eax, %eax

.LW_vec:
        cmpq    %r15, %rax
        jge     .LW_reduce

        vmovupd (%r13,%rax,8), %ymm3
        vmulpd  (%r11,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2

        addq    $4, %rax
        jmp     .LW_vec

.LW_reduce:
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vpermilpd $1, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2

.LW_tail:
        cmpq    %rdi, %rax
        jge     .LW_finish

        vmovsd  (%r13,%rax,8), %xmm3
        vmulsd  (%r11,%rax,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2

        incq    %rax
        jmp     .LW_tail

.LW_finish:
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  (%r10,%r14,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r10,%r14,8)

        leaq    (%r13,%rdi,8), %r13
        incq    %r14
        jmp     .LW_row

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        vzeroupper
        ret

        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits
