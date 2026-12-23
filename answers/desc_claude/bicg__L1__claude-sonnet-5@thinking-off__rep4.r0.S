# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
#
# Args (SysV):
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = s
#   r8  = q
#   r9  = p
#   r10 = r   (passed on stack... wait, SysV has 6 int regs: rdi,rsi,rdx,rcx,r8,r9)
#
# Actually with 7 arguments, the 7th (r) is passed on the stack at [rsp+8]
# after the call (return address at [rsp+0]).

.text
.globl bicg
.type bicg, @function

bicg:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    # stack is now 16-byte aligned minus return addr (6 pushes = 48 bytes + 8 ret = 56)
    # 7th argument "r" is at original [rsp_entry + 8], where rsp_entry is rsp at function entry
    # After 6 pushes, rsp = rsp_entry - 48
    # so r (7th arg) is at [rsp + 48 + 8] = [rsp + 56]
    movq    56(%rsp), %r11      # r11 = r pointer

    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = s
    movq    %r8,  %rbx          # rbx = q
    movq    %r9,  %rbp          # rbp = p
    # r11 = r

    # zero s[0..m-1]
    xorl    %eax, %eax
    cmpq    $1, %r12
    jl      .Lskip_zero         # m < 1 shouldn't happen, but guard
.Lzero_loop:
    movq    %r12, %rcx
.Lzero_body:
    xorl    %edx, %edx
    movq    %r15, %rdi
    movq    %r12, %rcx
    xorq    %rax, %rax
.Lzero_s:
    cmpq    %rcx, %rax
    jge     .Lskip_zero
    movq    $0, (%r15,%rax,8)
    incq    %rax
    jmp     .Lzero_s
.Lskip_zero:

    # if n < 1, nothing to do (but spec says n >= 1)
    xorq    %r10, %r10          # r10 = i (row index)

.Lrow_loop:
    cmpq    %r13, %r10
    jge     .Ldone

    # compute row base pointer: A + i*m*8
    movq    %r10, %rax
    imulq   %r12, %rax          # rax = i*m
    leaq    (%r14,%rax,8), %r9  # r9 = A + i*m*8  (pointer to row i)

    # load r[i] into xmm1 broadcast (scalar, will use movsd + broadcast)
    movsd   (%r11,%r10,8), %xmm0   # xmm0 = r[i]

    # vector sum accumulator for q[i]
    vxorpd  %ymm1, %ymm1, %ymm1    # accumulator for A[i][j]*p[j], 4 doubles

    # broadcast r[i] to ymm2
    vbroadcastsd %xmm0, %ymm2

    xorq    %rcx, %rcx             # j = 0

    movq    %r12, %rdx
    andq    $-4, %rdx              # rdx = m rounded down to multiple of 4

.Lcol_loop_vec:
    cmpq    %rdx, %rcx
    jge     .Lcol_loop_scalar_init

    # load A[i][j..j+3]
    vmovupd (%r9,%rcx,8), %ymm3
    # load p[j..j+3]
    vmovupd (%rbp,%rcx,8), %ymm4
    # q accumulator += A*p
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    # s[j..j+3] += r[i]*A[i][j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm6
    vmovupd (%r15,%rcx,8), %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r15,%rcx,8)

    addq    $4, %rcx
    jmp     .Lcol_loop_vec

.Lcol_loop_scalar_init:
    # horizontal sum of ymm1 into scalar xmm1
    vextractf128 $1, %ymm1, %xmm8
    vhaddpd  %xmm8, %xmm1, %xmm1    # not fully correct alone; do stepwise below

    # Proper horizontal reduction:
    # ymm1 = [a0,a1,a2,a3]; we want a0+a1+a2+a3
    # xmm8 currently holds [a2,a3]; vhaddpd above combined lower 128 lanes incorrectly if used directly.
    # Redo reduction cleanly:
    jmp .Lreduce_fixed

.Lreduce_fixed:
    vextractf128 $1, %ymm1, %xmm9      # xmm9 = [a2,a3]
    vextractf128 $0, %ymm1, %xmm10     # xmm10 = [a0,a1]
    vaddpd  %xmm9, %xmm10, %xmm10      # xmm10 = [a0+a2, a1+a3]
    vhaddpd %xmm10, %xmm10, %xmm10     # xmm10[0] = a0+a2+a1+a3
    movsd   %xmm10, %xmm1              # scalar accumulator in xmm1

.Lcol_loop_scalar:
    cmpq    %r12, %rcx
    jge     .Lstore_q

    movsd   (%r9,%rcx,8), %xmm3        # A[i][j]
    movsd   (%rbp,%rcx,8), %xmm4       # p[j]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm1               # q accumulator += A*p

    movsd   (%r9,%rcx,8), %xmm5        # A[i][j] again
    mulsd   %xmm0, %xmm5               # r[i]*A[i][j]
    movsd   (%r15,%rcx,8), %xmm6       # s[j]
    addsd   %xmm5, %xmm6
    movsd   %xmm6, (%r15,%rcx,8)

    incq    %rcx
    jmp     .Lcol_loop_scalar

.Lstore_q:
    movsd   %xmm1, (%rbx,%r10,8)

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
