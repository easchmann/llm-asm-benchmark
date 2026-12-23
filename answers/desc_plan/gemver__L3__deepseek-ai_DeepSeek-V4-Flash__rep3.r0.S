        .text
        .globl  gemver
        .type   gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x,
#             const double *y, const double *z)
#
# System V AMD64: rdi=n, xmm0=alpha, xmm1=beta, rcx=A,
#                 r8=u1, r9=v1, stack: u2, v2, w, x, y, z
# We will use r12–r15 and rbx/rbp as callee-saved.

gemver:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              # n
        movq    %rcx, %r12              # A
        movq    %r8,  %r13              # u1
        movq    %r9,  %r14              # v1

        # Load stack arguments
        movq    48(%rsp), %r15          # u2   (after 6 pushes: 6*8=48)
        movq    56(%rsp), %r8           # v2
        movq    64(%rsp), %r9           # w
        movq    72(%rsp), %r10          # x
        movq    80(%rsp), %r11          # y
        movq    88(%rsp), %rsi          # z

        # Save alpha, beta in xmm12, xmm13
        vmovapd %xmm0, %xmm12
        vmovapd %xmm1, %xmm13

        # Allocate stack for temp array (size n*8, aligned up)
        movq    %rbx, %rax
        shlq    $3, %rax                # n*8
        addq    $15, %rax
        andq    $-16, %rax
        subq    %rax, %rsp
        movq    %rsp, %rbp              # temp array starts at %rsp

        # ------------------------------------------------------------
        # Step 1: A += u1 * v1^T + u2 * v2^T
        # For each row i: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
        # ------------------------------------------------------------
        xorl    %edi, %edi              # i = 0
.L1_row_loop:
        cmpq    %rbx, %rdi
        jge     .L1_done

        # Load u1[i], u2[i]
        movq    %rdi, %rax
        shlq    $3, %rax                # i*8
        vmovsd  (%r13,%rax), %xmm0      # u1[i]
        vmovsd  (%r15,%rax), %xmm1      # u2[i]
        vbroadcastsd %xmm0, %ymm10      # u1i broadcast
        vbroadcastsd %xmm1, %ymm11      # u2i broadcast

        # Row pointer: A + i*n
        movq    %rdi, %rax
        imulq   %rbx, %rax
        shlq    $3, %rax
        leaq    (%r12,%rax), %rsi       # row_ptr

        # Inner loop over columns, 4 at a time
        xorl    %ecx, %ecx              # j = 0
        movq    %rbx, %rdx
        shrq    $2, %rdx                # n/4
        je      .L1_tail

.L1_vec_loop:
        # v1[j..j+3], v2[j..j+3]
        vmovupd (%r14,%rcx,8), %ymm0
        vmovupd (%r8,%rcx,8), %ymm1

        vmulpd  %ymm10, %ymm0, %ymm2    # u1i * v1[j]
        vfmadd231pd %ymm11, %ymm1, %ymm2 # + u2i * v2[j]

        vmovupd (%rsi,%rcx,8), %ymm3
        vaddpd  %ymm2, %ymm3, %ymm3
        vmovupd %ymm3, (%rsi,%rcx,8)

        addq    $4, %rcx
        decq    %rdx
        jne     .L1_vec_loop

.L1_tail:
        # Scalar tail for remaining columns
.L1_tail_loop:
        cmpq    %rbx, %rcx
        jge     .L1_next_row

        vmovsd  (%r14,%rcx,8), %xmm0    # v1[j]
        vmovsd  (%r8,%rcx,8), %xmm1     # v2[j]
        vmulsd  %xmm10, %xmm0, %xmm2    # u1i * v1[j]
        vfmadd231sd %xmm11, %xmm1, %xmm2 # + u2i * v2[j]
        vmovsd  (%rsi,%rcx,8), %xmm3
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%rsi,%rcx,8)

        incq    %rcx
        jmp     .L1_tail_loop

.L1_next_row:
        incq    %rdi
        jmp     .L1_row_loop

.L1_done:

        # ------------------------------------------------------------
        # Step 2: x = x + beta * (A^T * y) + z
        # Use temp array of size n to accumulate A^T*y
        # ------------------------------------------------------------
        # Initialize temp to 0.0
        xorl    %edi, %edi
        pxor    %xmm0, %xmm0
.L2_init_loop:
        cmpq    %rbx, %rdi
        jge     .L2_init_done
        vmovsd  %xmm0, (%rbp,%rdi,8)
        incq    %rdi
        jmp     .L2_init_loop
.L2_init_done:

        # Outer loop over rows j of A
        xorl    %edi, %edi              # j = 0
.L2_row_loop:
        cmpq    %rbx, %rdi
        jge     .L2_rows_done

        # y[j]
        vmovsd  (%r11,%rdi,8), %xmm0
        vbroadcastsd %xmm0, %ymm10      # y[j] broadcast

        # Row pointer: A + j*n
        movq    %rdi, %rax
        imulq   %rbx, %rax
        shlq    $3, %rax
        leaq    (%r12,%rax), %rsi

        # Inner loop over columns i, 4 at a time
        xorl    %ecx, %ecx              # i = 0
        movq    %rbx, %rdx
        shrq    $2, %rdx
        je      .L2_tail

.L2_vec_loop:
        vmovupd (%rsi,%rcx,8), %ymm0    # A[j][i..i+3]
        vmulpd  %ymm10, %ymm0, %ymm1
        vmovupd (%rbp,%rcx,8), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rbp,%rcx,8)

        addq    $4, %rcx
        decq    %rdx
        jne     .L2_vec_loop

.L2_tail:
.L2_tail_loop:
        cmpq    %rbx, %rcx
        jge     .L2_next_row_j

        vmovsd  (%rsi,%rcx,8), %xmm0
        vmulsd  %xmm10, %xmm0, %xmm1
        vmovsd  (%rbp,%rcx,8), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rbp,%rcx,8)

        incq    %rcx
        jmp     .L2_tail_loop

.L2_next_row_j:
        incq    %rdi
        jmp     .L2_row_loop

.L2_rows_done:

        # Now do x[i] = x[i] + beta * temp[i] + z[i]
        xorl    %edi, %edi
.L2_x_update_loop:
        cmpq    %rbx, %rdi
        jge     .L2_done

        vmovsd  (%rbp,%rdi,8), %xmm0    # temp[i]
        vmulsd  %xmm13, %xmm0, %xmm0    # beta * temp[i]
        vmovsd  (%r10,%rdi,8), %xmm1    # x[i]
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%rsi,%rdi,8), %xmm2    # z[i]
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%r10,%rdi,8)

        incq    %rdi
        jmp     .L2_x_update_loop
.L2_done:

        # ------------------------------------------------------------
        # Step 3: w = w + alpha * (A * x)
        # ------------------------------------------------------------
        xorl    %edi, %edi              # i = 0
.L3_row_loop:
        cmpq    %rbx, %rdi
        jge     .L3_done

        # row pointer: A + i*n
        movq    %rdi, %rax
        imulq   %rbx, %rax
        shlq    $3, %rax
        leaq    (%r12,%rax), %rsi

        # accumulator = 0.0
        vxorps  %ymm14, %ymm14, %ymm14  # 4-lane accumulator

        xorl    %ecx, %ecx              # j = 0
        movq    %rbx, %rdx
        shrq    $2, %rdx
        je      .L3_tail

.L3_vec_loop:
        vmovupd (%rsi,%rcx,8), %ymm0    # A[i][j..j+3]
        vmovupd (%r10,%rcx,8), %ymm1    # x[j..j+3]
        vfmadd231pd %ymm0, %ymm1, %ymm14 # sum += a*x

        addq    $4, %rcx
        decq    %rdx
        jne     .L3_vec_loop

        # Horizontal sum of ymm14
        vhaddpd %ymm14, %ymm14, %ymm14
        vhaddpd %ymm14, %ymm14, %ymm14
        # Now low 64 bits of xmm14 contains sum
        vmovsd  %xmm14, %xmm0

.L3_tail:
.L3_tail_loop:
        cmpq    %rbx, %rcx
        jge     .L3_finish_row

        vmovsd  (%rsi,%rcx,8), %xmm1
        vmovsd  (%r10,%rcx,8), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        incq    %rcx
        jmp     .L3_tail_loop

.L3_finish_row:
        # w[i] += alpha * sum
        vmulsd  %xmm12, %xmm0, %xmm0
        vmovsd  (%r9,%rdi,8), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9,%rdi,8)

        incq    %rdi
        jmp     .L3_row_loop

.L3_done:

        # Deallocate temp space
        movq    %rbp, %rsp

        # Restore callee-saved registers
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx

        ret
        .size   gemver, .-gemver
