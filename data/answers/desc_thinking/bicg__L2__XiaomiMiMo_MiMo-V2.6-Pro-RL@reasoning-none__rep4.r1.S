        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12          # r12 = m
        movq    %rsi, %r13          # r13 = n
        movq    %rdx, %r14          # r14 = A
        movq    %rcx, %r15          # r15 = s
        # r8 = q, r9 = p kept in place (never call anything)
        movq    16(%rbp), %rdi      # rdi = r

        # ---- Zero s (m doubles at %r15) ----
        vpxor   %ymm0, %ymm0, %ymm0
        movq    %r15, %rax
        movq    %r12, %rcx
        movq    %rcx, %rsi
        shrq    $2, %rsi
        testq   %rsi, %rsi
        jz      .Lzero_s_rem
.Lzero_s_vec:
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        decq    %rsi
        jnz     .Lzero_s_vec
        andq    $3, %rcx
.Lzero_s_rem:
        testq   %rcx, %rcx
        jz      .Lzero_s_done
.Lzero_s_scalar:
        vmovsd  %xmm0, (%rax)
        addq    $8, %rax
        decq    %rcx
        jnz     .Lzero_s_scalar
.Lzero_s_done:

        # ---- Zero q (n doubles at %r8) ----
        vpxor   %ymm0, %ymm0, %ymm0
        movq    %r8, %rax
        movq    %r13, %rcx
        movq    %rcx, %rsi
        shrq    $2, %rsi
        testq   %rsi, %rsi
        jz      .Lzero_q_rem
.Lzero_q_vec:
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        decq    %rsi
        jnz     .Lzero_q_vec
        andq    $3, %rcx
.Lzero_q_rem:
        testq   %rcx, %rcx
        jz      .Lzero_q_done
.Lzero_q_scalar:
        vmovsd  %xmm0, (%rax)
        addq    $8, %rax
        decq    %rcx
        jnz     .Lzero_q_scalar
.Lzero_q_done:

        xorq    %rbx, %rbx          # i = 0
.Lrow_loop:
        cmpq    %r13, %rbx
        jge     .Ldone

        # rsi = &A[i][0]
        movq    %r12, %rax
        imulq   %rbx, %rax
        leaq    (%r14,%rax,8), %rsi

        # ymm7 = r[i] broadcast
        vbroadcastsd (%rdi,%rbx,8), %ymm7

        # Vector accumulator ymm0 (4 lanes), scalar tail accumulator xmm6
        vpxor   %ymm0, %ymm0, %ymm0
        vxorpd  %xmm6, %xmm6, %xmm6

        movq    %r15, %r10          # r10 = &s[0]
        movq    %r9,  %r11          # r11 = &p[0]
        movq    %r12, %rax
        movq    %rax, %rcx
        shrq    $2, %rcx
        testq   %rcx, %rcx
        jz      .Lrow_rem

.Lrow_vec:
        vmovupd (%rsi),  %ymm1      # A[i, j..j+3]
        vmovupd (%r11),  %ymm2      # p[j..j+3]
        vmovupd (%r10),  %ymm5      # s[j..j+3]
        vmulpd  %ymm2, %ymm1, %ymm3 # a*p
        vaddpd  %ymm3, %ymm0, %ymm0 # acc += a*p
        vmulpd  %ymm7, %ymm1, %ymm4 # a * r[i]
        vaddpd  %ymm5, %ymm4, %ymm5
        vmovupd %ymm5, (%r10)
        addq    $32, %rsi
        addq    $32, %r11
        addq    $32, %r10
        decq    %rcx
        jnz     .Lrow_vec

.Lrow_rem:
        movq    %rax, %rcx
        andq    $3, %rcx
        testq   %rcx, %rcx
        jz      .Lrow_reduce

.Lrow_scalar:
        vmovsd  (%rsi), %xmm1
        vmovsd  (%r11), %xmm2
        vmovsd  (%r10), %xmm5
        vmulsd  %xmm2, %xmm1, %xmm3
        vaddsd  %xmm3, %xmm6, %xmm6 # scalar acc into xmm6 (do NOT touch ymm0)
        vmulsd  %xmm7, %xmm1, %xmm4
        vaddsd  %xmm5, %xmm4, %xmm5
        vmovsd  %xmm5, (%r10)
        addq    $8, %rsi
        addq    $8, %r11
        addq    $8, %r10
        decq    %rcx
        jnz     .Lrow_scalar

.Lrow_reduce:
        # reduce ymm0 (4 lanes) to a scalar, then add xmm6 tail
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0
        vaddsd  %xmm6, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8,%rbx,8)

        incq    %rbx
        jmp     .Lrow_loop

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
