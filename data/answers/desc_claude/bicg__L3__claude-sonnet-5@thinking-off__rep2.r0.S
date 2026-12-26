# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# s[j] = sum_i A[i*m+j] * r[i]   for j in [0, m)
# q[i] = sum_j A[i*m+j] * p[j]   for i in [0, n)
#
# System V AMD64 calling convention:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, stack: r

    .text
    .globl bicg
    .type bicg,@function
bicg:
    # save args we need across calls
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # m
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A
    movq    %rcx, %r15      # s
    movq    %r8,  %rbx      # q
    movq    %r9,  %rbp      # p
    movq    16(%rsp,%r12,0), %rax   # placeholder, fixed below

    # Actual 7th argument 'r' is on the stack at [rsp + 8*7] relative to
    # original entry, but after 6 pushes + nothing else, we must fetch it
    # before the pushes shift things. Recompute properly below.
    jmp     bicg_body

bicg_body:
    # r (7th arg) is at original rsp+8 (return addr) + 8 = offset 8 from
    # entry rsp, but after our 6 pushes (48 bytes) plus the call's return
    # address (8 bytes) already accounted in original frame, the stack
    # location of 'r' is at: current_rsp + 48 (pushes) + 8 (return addr)
    movq    48(%rsp), %r9    # r  (6*8 = 48 bytes of pushes, then ret addr, then arg)
    movq    %r9, %rsi        # reuse rsi for r pointer (n already saved in r13)

    # ---- Step 1: zero s[0..m-1] ----
    xorl    %eax, %eax
    movq    %r12, %rcx
    testq   %rcx, %rcx
    jz      skip_zero_s
zero_s_loop:
    movsd   %xmm0, (%r15,%rax,8)
    incq    %rax
    cmpq    %rcx, %rax
    jl      zero_s_loop
skip_zero_s:
    xorps   %xmm0, %xmm0

    # ---- Main loop over i (rows) ----
    xorq    %r10, %r10        # i = 0
    testq   %r13, %r13
    jz      done

row_loop:
    # pointer to row i: A + i*m*8
    movq    %r10, %rax
    imulq   %r12, %rax
    leaq    (%r14,%rax,8), %r9     # r9 = A_row = &A[i*m]

    # load r[i] (scalar, broadcast)
    movsd   (%rsi,%r10,8), %xmm1
    vbroadcastsd %xmm1, %ymm1       # ymm1 = r[i] broadcast

    # q[i] accumulator
    vxorpd  %ymm2, %ymm2, %ymm2     # accumulator for dot(A_row, p)

    xorq    %r8, %r8               # j = 0
    movq    %r12, %rdx
    movq    %rdx, %rcx
    andq    $-4, %rcx              # rcx = m rounded down to multiple of 4

    cmpq    $4, %rdx
    jl      tail_setup

avx_loop:
    cmpq    %rcx, %r8
    jge     tail_setup

    # load A_row[j..j+3]
    vmovupd (%r9,%r8,8), %ymm3

    # s[j..j+3] += A_row[j..j+3] * r[i]
    vmovupd (%r15,%r8,8), %ymm4
    vfmadd231pd %ymm3, %ymm1, %ymm4
    vmovupd %ymm4, (%r15,%r8,8)

    # q[i] += sum(A_row[j..j+3] * p[j..j+3])
    vmovupd (%rbp,%r8,8), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    addq    $4, %r8
    jmp     avx_loop

tail_setup:
    # horizontal sum of ymm2 into scalar xmm2
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2     # xmm2 low = partial sum

scalar_tail_loop:
    cmpq    %rdx, %r8
    jge     row_done

    movsd   (%r9,%r8,8), %xmm3      # A[i*m+j]

    # s[j] += A[i*m+j] * r[i]
    movsd   (%r15,%r8,8), %xmm4
    mulsd   %xmm1, %xmm3            # note: xmm1 holds broadcast r[i] in low qword too
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r15,%r8,8)

    # recompute A value for p multiply (xmm3 was overwritten)
    movsd   (%r9,%r8,8), %xmm3
    movsd   (%rbp,%r8,8), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm2

    incq    %r8
    jmp     scalar_tail_loop

row_done:
    movsd   %xmm2, (%rbx,%r10,8)    # q[i] = accumulated sum

    incq    %r10
    cmpq    %r13, %r10
    jl      row_loop

done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size bicg,.-bicg
