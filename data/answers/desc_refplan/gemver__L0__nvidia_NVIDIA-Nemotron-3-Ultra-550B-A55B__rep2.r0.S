.section .text
.globl gemver
.type gemver, @function

gemver:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments (after 5 pushes, they are at 48,56,64,72(%rsp))
    movq    48(%rsp), %r10      # w
    movq    56(%rsp), %r11      # x
    movq    64(%rsp), %rbx      # y
    movq    72(%rsp), %r12      # z

    # rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # xmm0 = alpha, xmm1 = beta

    # r15 = n & -4 (vector loop bound)
    movq    %rdi, %r15
    andq    $-4, %r15

    # r13 = current row of A, r14 = row index
    movq    %rsi, %r13
    xorq    %r14, %r14

/*------------------------------------------------------------
 * Loop 1: A = A + u1*v1^T + u2*v2^T
 *----------------------------------------------------------*/
.L1_outer:
    cmpq    %rdi, %r14
    jge     .L1_done

    # Broadcast u1[i] and u2[i]
    vmovsd  (%rdx,%r14,8), %xmm2
    vmovsd  (%r8,%r14,8), %xmm3
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3

    xorq    %rax, %rax          # column index j

.L1_vec:
    cmpq    %r15, %rax
    jge     .L1_scalar

    vmovupd (%rcx,%rax,8), %ymm4     # v1[j:j+3]
    vmovupd (%r9,%rax,8), %ymm5      # v2[j:j+3]
    vmovupd (%r13,%rax,8), %ymm6     # A[i][j:j+3]

    vmulpd  %ymm2, %ymm4, %ymm4      # u1[i]*v1
    vmulpd  %ymm3, %ymm5, %ymm5      # u2[i]*v2
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%r13,%rax,8)

    addq    $4, %rax
    jmp     .L1_vec

.L1_scalar:
    cmpq    %rdi, %rax
    jge     .L1_next_row

    vmovsd  (%rcx,%rax,8), %xmm4
    vmovsd  (%r9,%rax,8), %xmm5
    vmovsd  (%r13,%rax,8), %xmm6

    vmulsd  %xmm2, %xmm4, %xmm4
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm6, %xmm6
    vmovsd  %xmm6, (%r13,%rax,8)

    addq    $1, %rax
    jmp     .L1_scalar

.L1_next_row:
    leaq    (%r13,%rdi,8), %r13    # advance row pointer by n*8
    incq    %r14
    jmp     .L1_outer

.L1_done:

/*------------------------------------------------------------
 * Loop 2: x += beta * A^T * y
 *----------------------------------------------------------*/
    movq    %rsi, %r13             # reset row pointer to A
    xorq    %r14, %r14             # row index r = 0

.L2_outer:
    cmpq    %rdi, %r14
    jge     .L2_done

    # t = beta * y[r]
    vmovsd  (%rbx,%r14,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2    # xmm1 = beta
    vbroadcastsd %xmm2, %ymm2

    xorq    %rax, %rax

.L2_vec:
    cmpq    %r15, %rax
    jge     .L2_scalar

    vmovupd (%r11,%rax,8), %ymm3   # x[c:c+3]
    vmovupd (%r13,%rax,8), %ymm4   # A[r][c:c+3]

    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .L2_vec

.L2_scalar:
    cmpq    %rdi, %rax
    jge     .L2_next_row

    vmovsd  (%r11,%rax,8), %xmm3
    vmovsd  (%r13,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r11,%rax,8)

    addq    $1, %rax
    jmp     .L2_scalar

.L2_next_row:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    jmp     .L2_outer

.L2_done:

/*------------------------------------------------------------
 * Loop 3: x += z
 *----------------------------------------------------------*/
    xorq    %rax, %rax

.L3_vec:
    cmpq    %r15, %rax
    jge     .L3_scalar

    vmovupd (%r11,%rax,8), %ymm2
    vmovupd (%r12,%rax,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .L3_vec

.L3_scalar:
    cmpq    %rdi, %rax
    jge     .L3_done

    vmovsd  (%r11,%rax,8), %xmm2
    vmovsd  (%r12,%rax,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)

    addq    $1, %rax
    jmp     .L3_scalar

.L3_done:

/*------------------------------------------------------------
 * Loop 4: w += alpha * A * x
 *----------------------------------------------------------*/
    movq    %rsi, %r13             # reset row pointer to A
    xorq    %r14, %r14             # row index i = 0
    vxorpd  %xmm5, %xmm5, %xmm5    # scalar remainder accumulator

.L4_outer:
    cmpq    %rdi, %r14
    jge     .L4_done

    vxorpd  %ymm2, %ymm2, %ymm2    # vector accumulator
    xorq    %rax, %rax

.L4_vec:
    cmpq    %r15, %rax
    jge     .L4_scalar

    vmovupd (%r13,%rax,8), %ymm3   # A[i][j:j+3]
    vmovupd (%r11,%rax,8), %ymm4   # x[j:j+3]
    vmulpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %rax
    jmp     .L4_vec

.L4_scalar:
    cmpq    %rdi, %rax
    jge     .L4_reduce

    vmovsd  (%r13,%rax,8), %xmm3
    vmovsd  (%r11,%rax,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5

    addq    $1, %rax
    jmp     .L4_scalar

.L4_reduce:
    # Horizontal sum of ymm2 (4 lanes)
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2    # xmm2[0] = sum of 4 lanes
    vaddsd  %xmm5, %xmm2, %xmm2    # add scalar remainder
    vmulsd  %xmm0, %xmm2, %xmm2    # scale by alpha (xmm0)

    vmovsd  (%r10,%r14,8), %xmm3   # w[i]
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%r14,8)

    # Next row
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    vxorpd  %xmm5, %xmm5, %xmm5    # clear scalar accumulator
    jmp     .L4_outer

.L4_done:

/*------------------------------------------------------------
 * Epilogue
 *----------------------------------------------------------*/
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
