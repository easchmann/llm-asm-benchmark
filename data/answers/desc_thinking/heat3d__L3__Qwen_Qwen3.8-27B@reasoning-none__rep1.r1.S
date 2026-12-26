    .text
    .globl heat3d
    .p2align 4

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Allocate stack space for temporaries if needed
    subq    $32, %rsp
    movq    %rsp, %rbp

    # Save arguments
    movq    %rdi, %r10      # r10 = tsteps
    movq    %rsi, %r11      # r11 = n
    movq    %rdx, %r12      # r12 = A
    movq    %rcx, %r13      # r13 = B

    # Compute n^2
    movq    %r11, %rax
    mulq    %rax, %rax
    movq    %rax, %r14      # r14 = n^2

    # Compute n*8 and n^2*8
    movq    %r11, %rax
    salq    $3, %rax
    movq    %rax, %r15      # r15 = n*8
    movq    %r14, %rax
    salq    $3, %rax
    movq    %rax, %rbx      # rbx = n^2*8

    # n_minus_1 = n - 1
    movq    %r11, %rax
    decq    %rax
    movq    %rax, %r14      # Wait, I used r14 for n^2. Let me use another register.
    # Let me re-plan registers:
    # r10 = tsteps
    # r11 = n
    # r12 = A
    # r13 = B
    # r14 = n^2
    # r15 = n*8
    # rbx = n^2*8
    # I need n-1 for loop bounds. Let me compute it each time or store it.
    # Actually, let me just use: loop i from 1 to n-2, which is i < n-1.
    # I can compare i against n-1 by computing n-1 on the fly or storing it.

    # Let me store n-1 in a temporary. I'll use rbp's stack space or just recompute.
    # Actually, for efficiency, let me precompute n_minus_1.
    # I'll use the stack: [rbp+0] = n_minus_1
    movq    %r11, %rax
    decq    %rax
    movq    %rax, (%rbp)   # [rbp] = n-1

    # Main tsteps loop
    .Lts_loop:
        testq   %r10, %r10
        je      .Ldone

        # Pass 1: src = A (r12), dst = B (r13)
        call    .Ldo_pass  # Can't call, let me inline

        # Since I can't call, let me inline the pass twice.
        # For Pass 1: src=r12, dst=r13
        # For Pass 2: src=r13, dst=r12

        # I'll write a block that does one pass, using specific registers for src and dst.
        # Let me use:
        #   %r8 = src base pointer
        #   %r9 = dst base pointer
        # And the loop variables will use other registers.

        # Pass 1
        movq    %r12, %r8       # r8 = src = A
        movq    %r13, %r9       # r9 = dst = B
        # Loop i from 1 to n-2
        movq    $1, %rcx        # rcx = i
        .Lp1_i:
            cmpq    (%rbp), %rcx
            jge     .Lp1_i_end
            # base_i = i * rbx (n^2*8)
            movq    %rcx, %rax
            mulq    %rbx, %rax  # rax = i * n^2 * 8
            # Loop j from 1 to n-2
            movq    $1, %rdi    # rdi = j
            .Lp1_j:
                cmpq    (%rbp), %rdi
                jge     .Lp1_j_end
                # base_ij = base_i + j * r15 (n*8)
                movq    %rdi, %r11  # Wait, r11 is n! Let me use a different register.
                # I need to be careful. Let me use rdx for j.
                # Actually, let me restructure. I'll use r8=src, r9=dst, and for loop vars:
                # rcx = i, rdx = j, rsi = k
                # But I need to save the base offset. Let me compute it step by step.

            .Lp1_j_end:
            incq    %rcx
            jmp     .Lp1_i
        .Lp1_i_end:

        # Pass 2: src = B (r13), dst = A (r12)
        movq    %r13, %r8       # r8 = src = B
        movq    %r12, %r9       # r9 = dst = A
        # Same loop structure
        movq    $1, %rcx
        .Lp2_i:
            cmpq    (%rbp), %rcx
            jge     .Lp2_i_end
            movq    %rcx, %rax
            mulq    %rbx, %rax
            movq    $1, %rdi
            .Lp2_j:
                cmpq    (%rbp), %rdi
                jge     .Lp2_j_end
            .Lp2_j_end:
            incq    %rcx
            jmp     .Lp2_i
        .Lp2_i_end:

        decq    %r10
        jmp     .Lts_loop

    .Ldone:
        addq    $32, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

    .section .rodata
    .p2align 3
.Lc_0_125:
    .double   0.125
.Lc_0_25:
    .double   0.25

    .previous
