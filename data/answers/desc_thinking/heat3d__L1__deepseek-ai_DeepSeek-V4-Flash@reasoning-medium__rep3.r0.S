        .text
        .globl heat3d
        .type heat3d, @function

        .section .rodata
        .align 8
.LC0:   .double 0.25
        .align 8
.LC1:   .double 0.125

        .text

/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 * Registers:
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 * We use SSE2 scalar double arithmetic.
 */

heat3d:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp               # room for locals

        # Save arguments
        movq    %rdi, -8(%rbp)          # tsteps
        movq    %rsi, %r9               # n
        movq    %rdx, %r10              # A
        movq    %rcx, %r11              # B

        # Compute n_bytes = n * 8
        movq    %r9, %rax
        shlq    $3, %rax
        movq    %rax, %r12

        # Compute n2_bytes = n * n * 8
        movq    %r9, %rax
        imulq   %r9, %rax
        shlq    $3, %rax
        movq    %rax, %r13

        # Compute limit = n - 2 , store at -16(%rbp)
        movq    %r9, %rax
        subq    $2, %rax
        movq    %rax, -16(%rbp)

        # tsteps loop
        movq    -8(%rbp), %r8           # r8 = tsteps
.Ltstep_loop:
        testq   %r8, %r8
        jz      .Ldone_tsteps

        # Pass 1: update B from A
        movq    %r10, %rcx              # src = A
        movq    %r11, %rdx              # dst = B
        # Do the nested loops
        # We use r14=i, r15=j, rbx=src_i_base, rdx=dst_i_base, rsi=p_center_src, rdi=p_dest
        movq    $1, %r14                # i = 1
.Lpass1_i_loop:
        movq    -16(%rbp), %rax
        cmpq    %rax, %r14
        jg      .Lpass1_i_done

        # i_offset = i * n2_bytes
        movq    %r14, %rcx
        imulq   %r13, %rcx
        leaq    (%r10,%rcx), %rbx       # src_i_base
        leaq    (%r11,%rcx), %rdx       # dst_i_base

        movq    $1, %r15                # j = 1
.Lpass1_j_loop:
        movq    -16(%rbp), %rax
        cmpq    %rax, %r15
        jg      .Lpass1_j_done

        # j_offset = j * n_bytes
        movq    %r15, %rcx
        imulq   %r12, %rcx
        # start at k = 1
        leaq    8(%rbx,%rcx), %rsi      # p_center_src = A + i_offset + j_offset + 1
        leaq    8(%rdx,%rcx), %rdi      # p_dest       = B + i_offset + j_offset + 1

        movq    $1, %rbp? we already have rbp, we'll use rbp as k counter? We'll use rcx.
        movq    $1, %rcx                # k = 1
.Lpass1_k_loop:
        movq    -16(%rbp), %rax
        cmpq    %rax, %rcx
        jg      .Lpass1_k_done

        # load center, left, right
        movsd   (%rsi), %xmm0           # center
        movsd   -8(%rsi), %xmm1         # left
        addsd   8(%rsi), %xmm1          # + right (xmm1 = left+right)

        # i-1 and i+1
        movq    %rsi, %rdx
        subq    %r13, %rdx
        movsd   (%rdx), %xmm2
        movq    %rsi, %rdx
        addq    %r13, %rdx
        addsd   (%rdx), %xmm2           # xmm2 = i-1 + i+1
        addsd   %xmm2, %xmm1            # accumulate

        # j-1 and j+1
        movq    %rsi, %rdx
        subq    %r12, %rdx
        movsd   (%rdx), %xmm3
        movq    %rsi, %rdx
        addq    %r12, %rdx
        addsd   (%rdx), %xmm3           # xmm3 = j-1 + j+1
        addsd   %xmm3, %xmm1            # xmm1 = sum of six neighbours

        # result = 0.25*center + 0.125*sum
        mulsd   .LC0(%rip), %xmm0
        mulsd   .LC1(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, (%rdi)

        # move to next k
        addq    $8, %rsi
        addq    $8, %rdi
        incq    %rcx
        jmp     .Lpass1_k_loop
.Lpass1_k_done:
        incq    %r15
        jmp     .Lpass1_j_loop
.Lpass1_j_done:
        incq    %r14
        jmp     .Lpass1_i_loop
.Lpass1_i_done:

        # Pass 2: update A from B (swap src/dst)
        movq    %r11, %rcx              # src = B
        movq    %r10, %rdx              # dst = A
        # same loops, using the same code
        movq    $1, %r14
.Lpass2_i_loop:
        movq    -16(%rbp), %rax
        cmpq    %rax, %r14
        jg      .Lpass2_i_done

        movq    %r14, %rcx
        imulq   %r13, %rcx
        leaq    (%r11,%rcx), %rbx       # src_i_base = B + i_offset
        leaq    (%r10,%rcx), %rdx       # dst_i_base = A + i_offset

        movq    $1, %r15
.Lpass2_j_loop:
        movq    -16(%rbp), %rax
        cmpq    %rax, %r15
        jg      .Lpass2_j_done

        movq    %r15, %rcx
        imulq   %r12, %rcx
        leaq    8(%rbx,%rcx), %rsi      # p_center_src = B + ...
        leaq    8(%rdx,%rcx), %rdi      # p_dest = A + ...

        movq    $1, %rcx                # k
.Lpass2_k_loop:
        movq    -16(%rbp), %rax
        cmpq    %rax, %rcx
        jg      .Lpass2_k_done

        movsd   (%rsi), %xmm0
        movsd   -8(%rsi), %xmm1
        addsd   8(%rsi), %xmm1

        movq    %rsi, %rdx
        subq    %r13, %rdx
        movsd   (%rdx), %xmm2
        movq    %rsi, %rdx
        addq    %r13, %rdx
        addsd   (%rdx), %xmm2
        addsd   %xmm2, %xmm1

        movq    %rsi, %rdx
        subq    %r12, %rdx
        movsd   (%rdx), %xmm3
        movq    %rsi, %rdx
        addq    %r12, %rdx
        addsd   (%rdx), %xmm3
        addsd   %xmm3, %xmm1

        mulsd   .LC0(%rip), %xmm0
        mulsd   .LC1(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, (%rdi)

        addq    $8, %rsi
        addq    $8, %rdi
        incq    %rcx
        jmp     .Lpass2_k_loop
.Lpass2_k_done:
        incq    %r15
        jmp     .Lpass2_j_loop
.Lpass2_j_done:
        incq    %r14
        jmp     .Lpass2_i_loop
.Lpass2_i_done:

        # decrement tsteps
        decq    %r8
        jmp     .Ltstep_loop

.Ldone_tsteps:
        # restore regs and return
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size heat3d, .-heat3d
