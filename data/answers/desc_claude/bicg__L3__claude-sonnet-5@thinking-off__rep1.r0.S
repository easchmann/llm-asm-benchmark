.text
.globl bicg
.type bicg,@function

# void bicg(long m, long n, const double *A, double *s, double *q,
#            const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, stack: r
#
# s[j] = sum_i A[i*m+j] * r[i]   for j in 0..m-1
# q[i] = sum_j A[i*m+j] * p[j]   for i in 0..n-1

bicg:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    movq    %rdi, %r10      # m
    movq    %rsi, %r11      # n
    movq    %rdx, %r12      # A
    movq    %rcx, %r13      # s
    movq    %r8,  %r14      # q
    movq    %r9,  %r15      # p

    # fetch r (7th arg) from stack: after 6 pushes (48 bytes) + return addr (8 bytes)
    movq    56(%rsp), %rbp  # r

    # zero-initialize s[0..m-1]
    xorq    %rcx, %rcx
    vxorpd  %xmm0, %xmm0, %xmm0
.zero_s_loop:
    cmpq    %r10, %rcx
    jge     .zero_s_done
    movsd   %xmm0, (%r13,%rcx,8)
    incq    %rcx
    jmp     .zero_s_loop
.zero_s_done:

    xorq    %r9, %r9        # i = 0
.row_loop:
    cmpq    %r11, %r9
    jge     .done

    # row pointer: A + i*m*8
    movq    %r9, %rax
    imulq   %r10, %rax
    leaq    (%r12,%rax,8), %rbx    # rbx = row pointer

    # broadcast r[i] into all 4 lanes of ymm1
    vbroadcastsd (%rbp,%r9,8), %ymm1

    vxorpd  %ymm2, %ymm2, %ymm2   # q[i] partial accumulator (4 lanes)

    xorq    %rcx, %rcx            # j = 0
    movq    %r10, %rdx
    andq    $-4, %rdx             # m rounded down to multiple of 4

.col_loop_vec:
    cmpq    %rdx, %rcx
    jge     .col_loop_vec_done

    vmovupd (%rbx,%rcx,8), %ymm3        # A[i,j..j+3]

    vmovupd (%r15,%rcx,8), %ymm4        # p[j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmulpd  %ymm3, %ymm1, %ymm6         # A[i,j..j+3] * r[i] (broadcast)
    vmovupd (%r13,%rcx,8), %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r13,%rcx,8)

    addq    $4, %rcx
    jmp     .col_loop_vec

.col_loop_vec_done:
    # horizontal sum of ymm2 (4 doubles) into scalar xmm9
    vextractf128 $1, %ymm2, %xmm8
    vaddpd  %xmm8, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovapd %xmm2, %xmm9

    # reload scalar r[i]
    vmovsd  (%rbp,%r9,8), %xmm1

.col_loop_scalar:
    cmpq    %r10, %rcx
    jge     .col_loop_scalar_done

    vmovsd  (%rbx,%rcx,8), %xmm3        # A[i,j]
    vmovsd  (%r15,%rcx,8), %xmm4        # p[j]
    vmulsd  %xmm3, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm9, %xmm9

    vmovsd  (%r13,%rcx,8), %xmm7        # s[j]
    vmulsd  %xmm3, %xmm1, %xmm6
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%r13,%rcx,8)

    incq    %rcx
    jmp     .col_loop_scalar

.col_loop_scalar_done:
    vmovsd  %xmm9, (%r14,%r9,8)    # store q[i]

    incq    %r9
    jmp     .row_loop

.done:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size bicg,.-bicg
