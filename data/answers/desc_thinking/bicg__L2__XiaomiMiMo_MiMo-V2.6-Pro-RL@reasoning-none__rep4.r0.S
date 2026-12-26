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
        # r8 = q  (non-callee-saved, no calls so fine)
        # r9 = p
        # arg 7 (r) at 16(%rbp)
        movq    16(%rbp), %rdi      # rdi = r
        # We need r throughout; save into r11? No we use r11 as scratch.
        # Use one of r10... but those are non-callee-saved, we have enough.
        # Let's put r in a register we don't need for loop: r10 is freed
        # Actually r8 and r9 stay (q and p). rdi = r. OK we use rdi.
        # Then loop uses rax, rcx, rsi, r10, r11 for scratch.

        # Zero s (r15, m = r12 elements)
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

        # Zero q (r8, n = r13)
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

        # Main loop: rows i = 0 .. n-1
        xorq    %rbx, %rbx          # i = 0
.Lrow_loop:
        cmpq    %r13, %rbx
        jge     .Ldone

        # rsi = A + i*m*8
        movq    %r12, %rax
        imulq   %rbx, %rax          # rax = m * i
        leaq    (%r14,%rax,8), %rsi # rsi = &A[i][0]

        # ymm7 = broadcast of r[i]
        vbroadcastsd (%rdi,%rbx,8), %ymm7

        # Dot accumulator
        vpxor   %ymm0, %ymm0, %ymm0

        # j loop pointers
        movq    %r15, %r10          # r10 = s
        movq    %r9,  %r11          # r11 = p
        movq    %r12, %rax          # rax = m
        movq    %rax, %rcx
        shrq    $2, %rcx            # rcx = m/4
        testq   %rcx, %rcx
        jz      .Lrow_rem

.Lrow_vec:
        vmovupd (%rsi),  %ymm1     # A_i[j..j+3]
        vmovupd (%r11),  %ymm2     # p[j..j+3]
        vmovupd (%r10),  %ymm5     # s[j..j+3]
        vmulpd  %ymm2, %ymm1, %ymm3  # a*p
        vaddpd  %ymm3, %ymm0, %ymm0  # acc += a*p
        vmulpd  %ymm7, %ymm1, %ymm4  # a * r[i]
        vaddpd  %ymm5, %ymm4, %ymm5  # s + a*r[i]
        vmovupd %ymm5, (%r10)        # store s
        addq    $32, %rsi
        addq    $32, %r11
        addq    $32, %r10
        decq    %rcx
        jnz     .Lrow_vec

.Lrow_rem:
        movq    %rax, %rcx
        andq    $3, %rcx
        testq   %rcx, %rcx
        jz      .Lrow_store

.Lrow_scalar:
        vmovsd  (%rsi), %xmm1
        vmovsd  (%r11), %xmm2
        vmovsd  (%r10), %xmm5
        vmulsd  %xmm2, %xmm1, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        vmulsd  %xmm7, %xmm1, %xmm4
        vaddsd  %xmm5, %xmm4, %xmm5
        vmovsd  %xmm5, (%r10)
        addq    $8, %rsi
        addq    $8, %r11
        addq    $8, %r10
        decq    %rcx
        jnz     .Lrow_scalar

.Lrow_store:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0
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
