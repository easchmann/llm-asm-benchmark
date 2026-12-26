    .text
    .globl gemver
    .type gemver, @function
    .code32

    .code64

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    # Allocate space for local variables
    subq    $128, %rsp

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to local slots
    # Args: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    # Stack: w, x, y, z
    movq    %rdi, -8(%rbp)       # n
    movsd   %xmm0, -16(%rbp)     # alpha
    movsd   %xmm1, -24(%rbp)     # beta
    movq    %rsi, -32(%rbp)      # A
    movq    %rdx, -40(%rbp)      # u1
    movq    %rcx, -48(%rbp)      # v1
    movq    %r8,  -56(%rbp)      # u2
    movq    %r9,  -64(%rbp)      # v2
    movq    8(%rbp), -72(%rbp)   # w
    movq    16(%rbp), -80(%rbp)  # x
    movq    24(%rbp), -88(%rbp)  # y
    movq    32(%rbp), -96(%rbp)  # z

    # Load n into %r15 for frequent use
    movq    -8(%rbp), %r15

    # ============================================================
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    xorl    %ecx, %ecx           # i = 0
.p1_i_loop:
    cmpq    %r15, %rcx
    jge     .p1_done

    # Load u1[i] and u2[i]
    movq    -40(%rbp), %r10      # u1 ptr
    movsd   (%r10,%rcx,8), %xmm0 # u1[i]
    movq    -56(%rbp), %r11      # u2 ptr
    movsd   (%r11,%rcx,8), %xmm1 # u2[i]

    # Row base: A + i*n
    movq    -32(%rbp), %r12      # A ptr
    movq    %rcx, %rdx
    imulq   %r15, %rdx
    leaq    (%r12,%rdx,8), %r13  # row base

    # j loop with AVX 2-wide
    xorl    %esi, %esi           # j_idx = 0
    movq    %r15, %rdx
    shrq    $1, %rdx             # n >> 1
.p1_j2_loop:
    testq   %rdx, %rdx
    jle     .p1_j_rem
    decq    %rdx

    movq    -48(%rbp), %r14      # v1 ptr
    movq    -64(%rbp), %rax      # v2 ptr

    vmovupd (%r14,%rsi,16), %ymm2   # v1[j..j+1]
    vmovupd (%rax,%rsi,16), %ymm3   # v2[j..j+1]
    vmulpd  %ymm0, %ymm2, %ymm4
    vmulpd  %ymm1, %ymm3, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm6

    vmovupd (%r13,%rsi,16), %ymm7
    vaddpd  %ymm7, %ymm6, %ymm7
    vmovupd %ymm7, (%r13,%rsi,16)

    incq    %rsi
    jmp     .p1_j2_loop

.p1_j_rem:
    movq    %r15, %rdx
    andq    $1, %rdx
    shll    $1, %esi             # esi *= 2, element index
.p1_jrem:
    testq   %rdx, %rdx
    jle     .p1_i_next
    movq    -48(%rbp), %rax
    movsd   (%rax,%rsi,8), %xmm2
    movq    -64(%rbp), %rax
    movsd   (%rax,%rsi,8), %xmm3
    mulsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    movsd   (%r13,%rsi,8), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r13,%rsi,8)
    addq    $4, %rsi
    decq    %rdx
    jmp     .p1_jrem

.p1_i_next:
    incq    %rcx
    jmp     .p1_i_loop

.p1_done:

    # ============================================================
    # Phase 2: x[i] += beta * sum_j A[j][i] * y[j]
    # ============================================================
    movq    -80(%rbp), %rbx      # x ptr
    movq    -88(%rbp), %r10      # y ptr
    movsd   -24(%rbp), %xmm1     # beta

    xorl    %ecx, %ecx           # i = 0
.p2_loop:
    cmpq    %r15, %rcx
    jge     .p2_done

    # Compute sum_j A[j][i] * y[j]
    xorpd   %xmm2, %xmm2         # acc = 0
    xorl    %edx, %edx           # j = 0
.p2_j_loop:
    cmpq    %r15, %rdx
    jge     .p2_j_done

    # A[j][i] = A + j*n + i
    movq    %rdx, %rax
    imulq   %r15, %rax
    addq    %rcx, %rax
    movq    -32(%rbp), %r12
    movsd   (%r12,%rax,8), %xmm3   # A[j][i]
    movsd   (%r10,%rdx,8), %xmm4   # y[j]
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2

    incq    %rdx
    jmp     .p2_j_loop

.p2_j_done:
    # x[i] += beta * acc
    mulsd   %xmm1, %xmm2          # beta * acc
    movsd   (%rbx,%rcx,8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rbx,%rcx,8)

    incq    %rcx
    jmp     .p2_loop

.p2_done:

    # ============================================================
    # Phase 3: x[i] += z[i]
    # ============================================================
    movq    -96(%rbp), %r10      # z ptr
    xorl    %ecx, %ecx
.p3_loop:
    cmpq    %r15, %rcx
    jge     .p3_done
    movsd   (%r10,%rcx,8), %xmm0
    movsd   (%rbx,%rcx,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rbx,%rcx,8)
    incq    %rcx
    jmp     .p3_loop
.p3_done:

    # ============================================================
    # Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # ============================================================
    movq    -72(%rbp), %r10      # w ptr
    movsd   -16(%rbp), %xmm1     # alpha

    xorl    %ecx, %ecx
.p4_loop:
    cmpq    %r15, %rcx
    jge     .p4_done

    # Row i of A: A + i*n
    movq    %rcx, %rdx
    imulq   %r15, %rdx
    movq    -32(%rbp), %r12
    leaq    (%r12,%rdx,8), %r13  # row base

    # sum_j A[i][j] * x[j]
    xorpd   %xmm2, %xmm2
    xorl    %edx, %edx
.p4_j_loop:
    cmpq    %r15, %rdx
    jge     .p4_j_done
    movsd   (%r13,%rdx,8), %xmm3
    movsd   (%rbx,%rdx,8), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    incq    %rdx
    jmp     .p4_j_loop

.p4_j_done:
    mulsd   %xmm1, %xmm2
    movsd   (%r10,%rcx,8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r10,%rcx,8)

    incq    %rcx
    jmp     .p4_loop

.p4_done:

    # Epilogue
    addq    $128, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
