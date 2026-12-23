# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
#
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r (7th arg on stack)
#
# s[j] = sum_i A[i*m+j] * r[i]   for j in 0..m-1
# q[i] = sum_j A[i*m+j] * p[j]   for i in 0..n-1

.globl bicg
.text
.p2align 4
bicg:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    # save args
    movq    %rdi, %rbx      # rbx = m
    movq    %rsi, %r12      # r12 = n
    movq    %rdx, %r13      # r13 = A
    movq    %rcx, %r14      # r14 = s
    movq    %r8,  %r15      # r15 = q
    movq    %r9,  %rbp      # rbp = p
    movq    8(%rsp,%rax,0), %r10   # placeholder, overwritten below

    # 7th argument (r) is at [rsp + 8*7] relative to entry rsp,
    # but we've pushed 6 registers (48 bytes) so now it's at [rsp + 48 + 8] = [rsp+56]
    movq    56(%rsp), %r9       # r9 = r  (overwrite r9 since p already saved in rbp)

    # zero s array: s[0..m-1] = 0
    xorq    %rax, %rax
    movq    %rbx, %rcx
    cmpq    $0, %rcx
    je      .Lskip_zero_s
.Lzero_s_loop:
    movq    $0, (%r14,%rax,8)
    incq    %rax
    cmpq    %rbx, %rax
    jl      .Lzero_s_loop
.Lskip_zero_s:

    xorq    %r10, %r10      # r10 = i, loop over rows (n rows)
    cmpq    $0, %r12
    je      .Ldone

.Lrow_loop:
    # row pointer: A + i*m*8
    movq    %r10, %rax
    imulq   %rbx, %rax
    leaq    (%r13,%rax,8), %rcx   # rcx = row pointer A[i*m + 0]

    # r_i = r[i]
    vmovsd  (%r9,%r10,8), %xmm0
    vmovddup %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0   # ymm0 = broadcast r[i]

    # accumulator for q[i]
    vxorpd  %ymm1, %ymm1, %ymm1

    xorq    %rdx, %rdx      # j = 0

    movq    %rbx, %rax
    andq    $-4, %rax       # rax = m rounded down to multiple of 4

    cmpq    $0, %rax
    je      .Lcol_tail_setup

.Lcol_loop:
    # load A[i, j..j+3]
    vmovupd (%rcx,%rdx,8), %ymm2
    # load p[j..j+3]
    vmovupd (%rbp,%rdx,8), %ymm3
    # load s[j..j+3]
    vmovupd (%r14,%rdx,8), %ymm4

    # s[j..j+3] += A[i,j..j+3] * r_i
    vmulpd  %ymm2, %ymm0, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rdx,8)

    # acc for q[i] += A[i,j..j+3] * p[j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1

    addq    $4, %rdx
    cmpq    %rax, %rdx
    jl      .Lcol_loop

.Lcol_tail_setup:
    # horizontal sum of ymm1 into scalar
    vextractf128 $1, %ymm1, %xmm7
    vaddpd  %xmm7, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    # xmm1 low = partial sum of q[i]

    cmpq    %rbx, %rdx
    jge     .Lstore_q

.Lcol_tail_loop:
    vmovsd  (%rcx,%rdx,8), %xmm2    # A[i,j]
    vmovsd  (%rbp,%rdx,8), %xmm3    # p[j]
    vmovsd  (%r14,%rdx,8), %xmm4    # s[j]

    vmulsd  %xmm2, %xmm0, %xmm5     # A[i,j]*r_i  (xmm0 lower lane = r_i)
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rdx,8)

    vmulsd  %xmm2, %xmm3, %xmm6
    vaddsd  %xmm6, %xmm1, %xmm1

    incq    %rdx
    cmpq    %rbx, %rdx
    jl      .Lcol_tail_loop

.Lstore_q:
    vmovsd  %xmm1, (%r15,%r10,8)

    vzeroupper
    incq    %r10
    cmpq    %r12, %r10
    jl      .Lrow_loop

.Ldone:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
