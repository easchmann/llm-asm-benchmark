.text
.globl bicg
.type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r is 7th arg on stack
bicg:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    movq    %rdi, %r12      # m
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A
    movq    %rcx, %r15      # s
    movq    %r8, %rbp       # q
    movq    %r9, %rbx       # p

    # fetch r from stack: 6 pushes (48 bytes) + return address (8 bytes) = 56
    movq    56(%rsp), %r9   # r

    # zero s[0..m-1]
    xorq    %rax, %rax
    testq   %r12, %r12
    jle     .Lskip_zero
.Lzero_loop_body:
    cmpq    %r12, %rax
    jge     .Lskip_zero
    movq    $0, (%r15,%rax,8)
    incq    %rax
    jmp     .Lzero_loop_body
.Lskip_zero:

    testq   %r13, %r13
    jle     .Ldone

    xorq    %r10, %r10      # i = 0
.Lrow_loop:
    cmpq    %r13, %r10
    jge     .Ldone

    movq    %r10, %rax
    imulq   %r12, %rax
    leaq    (%r14,%rax,8), %rcx   # &A[i*m]

    vmovsd  (%r9,%r10,8), %xmm1
    vmovddup %xmm1, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1   # broadcast r[i]

    xorq    %rsi, %rsi
    vxorpd  %ymm0, %ymm0, %ymm0

    movq    %r12, %r8
    andq    $-4, %r8

.Lcol_loop_vec:
    cmpq    %r8, %rsi
    jge     .Lcol_loop_tail_start

    vmovupd (%rcx,%rsi,8), %ymm2
    vmovupd (%rbx,%rsi,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmulpd  %ymm2, %ymm1, %ymm5
    vmovupd (%r15,%rsi,8), %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r15,%rsi,8)

    addq    $4, %rsi
    jmp     .Lcol_loop_vec

.Lcol_loop_tail_start:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm0, %xmm7

.Lcol_loop_tail:
    cmpq    %r12, %rsi
    jge     .Lcol_done

    vmovsd  (%rcx,%rsi,8), %xmm2
    vmovsd  (%rbx,%rsi,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm7, %xmm7

    vmovsd  (%r9,%r10,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vmovsd  (%r15,%rsi,8), %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r15,%rsi,8)

    incq    %rsi
    jmp     .Lcol_loop_tail

.Lcol_done:
    vmovsd  %xmm7, (%rbp,%r10,8)

    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size bicg, .-bicg
