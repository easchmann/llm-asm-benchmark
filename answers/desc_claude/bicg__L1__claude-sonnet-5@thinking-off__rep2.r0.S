# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
#
# Arguments (SysV AMD64):
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = s
#   r8  = q
#   r9  = p
#   [stack] r  (double *)
#
.globl bicg
.type bicg,@function

bicg:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    # save args into stable regs
    movq    %rdi, %r12        # m
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %r15        # s
    movq    %r8,  %rbx        # q
    movq    %r9,  %rbp        # p
    movq    8(%rsp+48), %r10  # placeholder, fixed below

    # fix: get r from stack (after 6 pushes, return addr is at 48(%rsp))
    movq    56(%rsp), %r10    # r (7th integer arg, on stack above return address)

    # zero s[0..m-1]
    xorq    %rax, %rax
    cmpq    $0, %r12
    jle     .Ldone_zero
.Lzero_loop:
    movq    $0, (%r15,%rax,8)
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lzero_loop
.Ldone_zero:

    testq   %r13, %r13
    jle     .Lend
    testq   %r12, %r12
    jle     .Lend

    xorq    %r8, %r8          # i = 0  (row index)
.Lrow_loop:
    # A_row = A + i*m*8
    movq    %r8, %rax
    imulq   %r12, %rax
    leaq    (%r14,%rax,8), %r9     # r9 = pointer to A[i][0]

    vxorpd  %ymm0, %ymm0, %ymm0    # accumulator for dot product (4 doubles)
    xorq    %rcx, %rcx             # j = 0

    movq    %r12, %rdx
    andq    $-4, %rdx               # m rounded down to multiple of 4

    cmpq    $0, %rdx
    je      .Lq_scalar_init

.Lq_vec_loop:
    vmovupd (%r9,%rcx,8), %ymm1     # A[i][j..j+3]
    vmovupd (%rbp,%rcx,8), %ymm2    # p[j..j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $4, %rcx
    cmpq    %rdx, %rcx
    jl      .Lq_vec_loop

    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Lq_scalar_init:
    vmovsd  %xmm0, %xmm0, %xmm0
.Lq_scalar_loop:
    cmpq    %r12, %rcx
    jge     .Lq_done
    vmovsd  (%r9,%rcx,8), %xmm1
    vmovsd  (%rbp,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lq_scalar_loop
.Lq_done:
    vmovsd  %xmm0, (%rbx,%r8,8)     # q[i] = sum

    # second inner loop: s[j] += r[i] * A[i][j]
    vmovsd  (%r10,%r8,8), %xmm3     # r[i]
    vinsertf128 $1, %xmm3, %ymm3, %ymm4
    vshufpd $0, %ymm4, %ymm4, %ymm4  # broadcast r[i] into all lanes? use simpler approach below

    # Simpler: broadcast using vbroadcastsd
    vbroadcastsd (%r10,%r8,8), %ymm3

    xorq    %rcx, %rcx
    movq    %r12, %rdx
    andq    $-4, %rdx
    cmpq    $0, %rdx
    je      .Ls_scalar

.Ls_vec_loop:
    vmovupd (%r9,%rcx,8), %ymm1      # A[i][j..j+3]
    vmovupd (%r15,%rcx,8), %ymm2     # s[j..j+3]
    vfmadd231pd %ymm1, %ymm3, %ymm2
    vmovupd %ymm2, (%r15,%rcx,8)
    addq    $4, %rcx
    cmpq    %rdx, %rcx
    jl      .Ls_vec_loop

.Ls_scalar:
    cmpq    %r12, %rcx
    jge     .Ls_done
    vmovsd  (%r10,%r8,8), %xmm3
    vmovsd  (%r9,%rcx,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vmovsd  (%r15,%rcx,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r15,%rcx,8)
    incq    %rcx
    jmp     .Ls_scalar
.Ls_done:

    incq    %r8
    cmpq    %r13, %r8
    jl      .Lrow_loop

.Lend:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size bicg,.-bicg
