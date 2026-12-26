# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

.globl atax
.text
atax:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r12      # m
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A
    movq    %rcx, %r15      # x
    movq    %r8,  %rbx      # y
    movq    %r9,  %rdi      # tmp -> reuse rdi

    # y[j] = 0.0 for j in [0, n)
    xorq    %rcx, %rcx
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r13, %rax
    cmpq    $4, %rax
    jl      .L_yzero_tail_setup

.L_yzero_vec:
    movq    %r13, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .L_yzero_tail_setup
    vmovupd %ymm0, (%rbx,%rcx,8)
    addq    $4, %rcx
    jmp     .L_yzero_vec

.L_yzero_tail_setup:
.L_yzero_tail:
    cmpq    %r13, %rcx
    jge     .L_m_loop_start
    movq    $0, (%rbx,%rcx,8)
    incq    %rcx
    jmp     .L_yzero_tail

.L_m_loop_start:
    xorq    %r8, %r8        # i = 0

.L_m_loop:
    cmpq    %r12, %r8
    jge     .L_done

    # row pointer = A + i*n*8
    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%r14,%rax,8), %r9   # row = &A[i*n]

    # compute tmp[i] = sum_j row[j] * x[j]
    vxorpd  %ymm1, %ymm1, %ymm1   # accumulator vector
    xorq    %rcx, %rcx

.L_dot_vec:
    movq    %r13, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .L_dot_tail_setup
    vmovupd (%r9,%rcx,8), %ymm2
    vmovupd (%r15,%rcx,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rcx
    jmp     .L_dot_vec

.L_dot_tail_setup:
    # horizontal sum of ymm1 into xmm0 scalar
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1   # xmm1[0] = sum

.L_dot_tail:
    cmpq    %r13, %rcx
    jge     .L_dot_done
    vmovsd  (%r9,%rcx,8), %xmm2
    vmovsd  (%r15,%rcx,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %rcx
    jmp     .L_dot_tail

.L_dot_done:
    movsd   %xmm1, (%rdi,%r8,8)   # tmp[i] = sum

    # broadcast tmp[i] into ymm4 for the update loop
    vbroadcastsd (%rdi,%r8,8), %ymm4
    vbroadcastsd (%rdi,%r8,8), %xmm5   # scalar version (just low lane needed)

    xorq    %rcx, %rcx

.L_upd_vec:
    movq    %r13, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .L_upd_tail_setup
    vmovupd (%r9,%rcx,8), %ymm2
    vmovupd (%rbx,%rcx,8), %ymm3
    vmulpd  %ymm2, %ymm4, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm2
    vmovupd %ymm2, (%rbx,%rcx,8)
    addq    $4, %rcx
    jmp     .L_upd_vec

.L_upd_tail_setup:
.L_upd_tail:
    cmpq    %r13, %rcx
    jge     .L_upd_done
    vmovsd  (%r9,%rcx,8), %xmm2
    vmovsd  (%rbx,%rcx,8), %xmm3
    vmulsd  %xmm5, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm2
    vmovsd  %xmm2, (%rbx,%rcx,8)
    incq    %rcx
    jmp     .L_upd_tail

.L_upd_done:
    incq    %r8
    jmp     .L_m_loop

.L_done:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
