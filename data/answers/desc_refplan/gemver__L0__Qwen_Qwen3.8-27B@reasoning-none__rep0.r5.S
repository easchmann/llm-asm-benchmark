    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # On entry (System V):
    # rdi = n
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8  = u2
    # r9  = v2
    # xmm0 = alpha
    # xmm1 = beta
    # Stack (after 5 pushes = 40 bytes):
    # Return address at 40(%rsp)
    # w at 48(%rsp)
    # x at 56(%rsp)
    # y at 64(%rsp)
    # z at 72(%rsp)

    # Save alpha and beta
    vmovsd  (%rsp), %xmm5    # Wait, alpha is in xmm0 on entry, let me save it properly
    # Actually, let me just save the values
    vmovapd %xmm0, %xmm7     # Save alpha to xmm7 (temporary)
    vmovapd %xmm1, %xmm6     # Save beta to xmm6 (temporary)
    # Now xmm7 = alpha, xmm6 = beta

    # Load w, x, y, z from stack
    movq    48(%rsp), %rbx   # rbx = w
    movq    56(%rsp), %r11   # r11 = x
    movq    64(%rsp), %r13   # r13 = y
    movq    72(%rsp), %r12   # r12 = z

    # Save n, A, and pointers
    movq    %rdi, %r15       # r15 = n
    movq    %rsi, %r14       # r14 = A
    # u1 in rdx, v1 in rcx, u2 in r8, v2 in r9
    # Let me save v1 to a register since we'll use rcx as loop counter
    # Actually, let me use rax for outer, rcx for inner
    # But I need v1. Let me save it.
    # I'll use r10 for v1 (caller-saved, OK)
    movq    %rcx, %r10       # r10 = v1
    # r8 = u2, r9 = v2, rdx = u1

    # ============ Step 1: Update A ============
    # A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorq    %rax, %rax       # i = 0

.Ls1_outer:
    cmpq    %r15, %rax
    jge     .Ls1_done

    # Load u1[i] and u2[i]
    vmovsd  (%rdx, %rax, 8), %xmm0   # u1[i]
    vmovsd  (%r8, %rax, 8), %xmm1    # u2[i]

    # Row pointer: A + i*n*8
    movq    %rax, %rdi
    imulq   %r15, %rdi
    imulq   $8, %rdi
    leaq    (%r14, %rdi), %rdi       # rdi = &A[i*n]

    xorq    %rcx, %rcx       # j = 0

.Ls1_inner:
    cmpq    %r15, %rcx
    jge     .Ls1_next_row

    # A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    leaq    (%rdi, %rcx, 8), %rax    # rax = &A[i*n+j]
    vmovsd  (%rax), %xmm2            # Load A[i*n+j]
    vmovsd  (%r10, %rcx, 8), %xmm3   # v1[j]
    vmulsd  %xmm3, %xmm0, %xmm3      # u1[i] * v1[j]
    vaddsd  %xmm3, %xmm2, %xmm2      # A + u1[i]*v1[j]
    vmovsd  (%r9, %rcx, 8), %xmm4    # v2[j]
    vmulsd  %xmm4, %xmm1, %xmm4      # u2[i] * v2[j]
    vaddsd  %xmm4, %xmm2, %xmm2      # + u2[i]*v2[j]
    vmovsd  %xmm2, (%rax)            # Store back

    incq    %rcx
    jmp     .Ls1_inner

.Ls1_next_row:
    incq    %rax
    jmp     .Ls1_outer

.Ls1_done:
    # ============ Step 2: x += beta * A^T * y ============
    # x[i] += beta * sum_j(A[j*n+i] * y[j])
    xorq    %rax, %rax       # i = 0

.Ls2_outer:
    cmpq    %r15, %rax
    jge     .Ls2_done

    xorpd   %xmm2, %xmm2     # accumulator = 0
    xorq    %rcx, %rcx       # j = 0

.Ls2_inner:
    cmpq    %r15, %rcx
    jge     .Ls2_end_j

    # A[j*n + i]
    movq    %rcx, %rdi
    imulq   %r15, %rdi
    addq    %rax, %rdi
    leaq    (%r14, %rdi, 8), %rdi   # rdi = &A[j*n+i]

    vmovsd  (%rdi), %xmm3           # A[j*n+i]
    vmovsd  (%r13, %rcx, 8), %xmm4  # y[j]
    vmulsd  %xmm4, %xmm3, %xmm3     # A[j*n+i] * y[j]
    vaddsd  %xmm3, %xmm2, %xmm2     # accumulate

    incq    %rcx
    jmp     .Ls2_inner

.Ls2_end_j:
    vmulsd  %xmm6, %xmm2, %xmm2     # beta * sum
    vmovsd  (%r11, %rax, 8), %xmm3  # x[i]
    vaddsd  %xmm2, %xmm3, %xmm3     # x[i] + beta * sum
    vmovsd  %xmm3, (%r11, %rax, 8)  # store x[i]

    incq    %rax
    jmp     .Ls2_outer

.Ls2_done:
    # ============ Step 3: x += z ============
    xorq    %rax, %rax

.Ls3_loop:
    cmpq    %r15, %rax
    jge     .Ls3_done

    vmovsd  (%r11, %rax, 8), %xmm0  # x[i]
    vmovsd  (%r12, %rax, 8), %xmm1  # z[i]
    vaddsd  %xmm1, %xmm0, %xmm0     # x[i] + z[i]
    vmovsd  %xmm0, (%r11, %rax, 8)  # store x[i]

    incq    %rax
    jmp     .Ls3_loop

.Ls3_done:
    # ============ Step 4: w += alpha * A * x ============
    # w[i] += alpha * sum_j(A[i*n+j] * x[j])
    xorq    %rax, %rax

.Ls4_outer:
    cmpq    %r15, %rax
    jge     .Ls4_done

    xorpd   %xmm2, %xmm2     # accumulator = 0
    xorq    %rcx, %rcx       # j = 0

.Ls4_inner:
    cmpq    %r15, %rcx
    jge     .Ls4_end_j

    # A[i*n + j]
    movq    %rax, %rdi
    imulq   %r15, %rdi
    addq    %rcx, %rdi
    leaq    (%r14, %rdi, 8), %rdi   # rdi = &A[i*n+j]

    vmovsd  (%rdi), %xmm3           # A[i*n+j]
    vmovsd  (%r11, %rcx, 8), %xmm4  # x[j]
    vmulsd  %xmm4, %xmm3, %xmm3     # A[i*n+j] * x[j]
    vaddsd  %xmm3, %xmm2, %xmm2     # accumulate

    incq    %rcx
    jmp     .Ls4_inner

.Ls4_end_j:
    vmulsd  %xmm7, %xmm2, %xmm2     # alpha * sum
    vmovsd  (%rbx, %rax, 8), %xmm3  # w[i]
    vaddsd  %xmm2, %xmm3, %xmm3     # w[i] + alpha * sum
    vmovsd  %xmm3, (%rbx, %rax, 8)  # store w[i]

    incq    %rax
    jmp     .Ls4_outer

.Ls4_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemver, .-gemver
