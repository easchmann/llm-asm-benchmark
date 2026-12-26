        .text
        .globl   mvt
        .type    mvt, @function

        .p2align 6
mvt:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12        # r12 = n
        movq    %rsi, %r13        # r13 = x1
        movq    %rdx, %r15        # r15 = x2 (was r10)
        movq    %rcx, %r14        # r14 = y_1
        movq    %r8,  %r8         # r8 = y_2 (keep as is)
        movq    %r9,  %r11        # r11 = A (changed to r11 to avoid r10 usage in part2)

        movq    %r12, %rbx
        shlq    $3, %rbx          # rbx = n*8  (row stride in bytes)

        # --- Part 1: x1[i] += sum_j A[i][j] * y_1[j] ---
        xorl    %edx, %edx        # i = 0

.L1_loop:
        cmpq    %r12, %rdx
        jge     .L1_done

        # row pointer
        movq    %rdx, %rsi
        imulq   %rbx, %rsi        # i * n * 8
        addq    %r11, %rsi        # rsi = &A[i][0]

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        movq    %r12, %rdi
        shrq    $3, %rdi          # chunks of 8
        movq    %r14, %rcx        # rcx walks y_1

        testq   %rdi, %rdi
        jz      .L1_rem

        .p2align 5
.L1_vec:
        vmovupd (%rsi),      %ymm8
        vmovupd 32(%rsi),    %ymm9
        vmovupd 64(%rsi),    %ymm10
        vmovupd 96(%rsi),    %ymm11

        vfmadd231pd (%rcx),      %ymm8,  %ymm0
        vfmadd231pd 32(%rcx),    %ymm9,  %ymm1
        vfmadd231pd 64(%rcx),    %ymm10, %ymm2
        vfmadd231pd 96(%rcx),    %ymm11, %ymm3

        addq    $128, %rsi
        addq    $128, %rcx
        decq    %rdi
        jnz     .L1_vec

.L1_rem:
        # Horizontal sum of 4 accumulators
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vextractf128 $1, %ymm0, %xmm8
        vaddpd  %xmm8, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = total

        movq    %r12, %rdi
        andq    $7, %rdi
        testq   %rdi, %rdi
        jz      .L1_finish

.L1_tail:
        vmovsd  (%rsi), %xmm8
        vmulsd  (%rcx), %xmm8, %xmm8
        vaddsd  %xmm8, %xmm0, %xmm0
        addq    $8, %rsi
        addq    $8, %rcx
        decq    %rdi
        jnz     .L1_tail

.L1_finish:
        vaddsd  (%r13, %rdx, 8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r13, %rdx, 8)

        incq    %rdx
        jmp     .L1_loop

.L1_done:

        # --- Part 2: x2[i] += sum_j A[j][i] * y_2[j] ---
        xorl    %edx, %edx        # i = 0

.L2_loop:
        cmpq    %r12, %rdx
        jge     .L2_done

        # try vector block of 4 columns
        movq    %r12, %rdi
        subq    %rdx, %rdi
        cmpq    $4, %rdi
        jl      .L2_scalar

.L2_vec_block:
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rdx, %rax
        shlq    $3, %rax
        addq    %r11, %rax           # &A[0][i]
        movq    %r8, %rcx
        movq    %r12, %rdi

.L2_vrow:
        vmovupd (%rax), %ymm2
        vbroadcastsd (%rcx), %ymm3
        vfmadd231pd %ymm3, %ymm2, %ymm0
        addq    %rbx, %rax
        addq    $8, %rcx
        decq    %rdi
        jnz     .L2_vrow

        vaddpd  (%r15, %rdx, 8), %ymm0, %ymm0
        vmovupd %ymm0, (%r15, %rdx, 8)

        addq    $4, %rdx
        jmp     .L2_loop

.L2_scalar:
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %rdx, %rax
        shlq    $3, %rax
        addq    %r11, %rax
        movq    %r8, %rcx
        movq    %r12, %rdi

.L2_srow:
        vmovsd  (%rax), %xmm1
        vmulsd  (%rcx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    %rbx, %rax
        addq    $8, %rcx
        decq    %rdi
        jnz     .L2_srow

        vaddsd  (%r15, %rdx, 8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r15, %rdx, 8)

        incq    %rdx
        jmp     .L2_loop

.L2_done:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
