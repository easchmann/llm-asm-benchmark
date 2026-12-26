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
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # fetch 7th argument 'r' from stack
    # after 6 pushes (48 bytes) + return address (8 bytes) = 56
    movq    56(%rsp), %r11   # r11 = r

    movq    %rdi, %r12      # m
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A
    movq    %rcx, %r15      # s
    movq    %r8,  %rbx      # q
    movq    %r9,  %rbp      # p
    movq    %r11, %rsi      # rsi now holds r pointer

    # ---- Step 1: zero s[0..m-1] ----
    xorps   %xmm0, %xmm0
    xorq    %rax, %rax
    movq    %r12, %rcx
    testq   %rcx, %rcx
    jz      skip_zero_s
zero_s_loop:
    movsd   %xmm0, (%r15,%rax,8)
    incq    %rax
    cmpq    %rcx, %rax
    jl      zero_s_loop
skip_zero_s:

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
    vmovsd  (%rsi,%r10,8), %xmm1, %xmm1
    vbroadcastsd %xmm1, %ymm1       # ymm1 = r[i] broadcast

    # q[i] accumulator
    vxorpd  %ymm2, %ymm2, %ymm2     # accumulator for dot(A_row, p)

    xorq    %r8, %r8               # j = 0
    movq    %r12, %rdx             # rdx = m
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
    movsd   (%r15,%r8,8), %xmm4
    mulsd   %xmm1, %xmm3            # xmm1 low qword holds r[i]
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r15,%r8,8)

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
