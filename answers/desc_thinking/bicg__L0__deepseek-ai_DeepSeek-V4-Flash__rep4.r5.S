    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Preserve arguments in callee-saved registers
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # s
    movq    %r8, %rbx           # q
    movq    %r9, %rax           # p
    movq    16(%rbp), %rdx      # r (since we pushed rbp + 5 pushes + sub 8)

    # Zero-initialize s[0..m-1]
    xorl    %ecx, %ecx
    xorps   %xmm0, %xmm0
.Lzero_s:
    cmpq    %r12, %rcx
    jge     .Lzero_done
    movsd   %xmm0, (%r15,%rcx,8)
    incq    %rcx
    jmp     .Lzero_s
.Lzero_done:

    # Outer loop: for (i = 0; i < n; i++)
    xorl    %r10d, %r10d         # i = 0
.Louter:
    cmpq    %r13, %r10
    jge     .Lfinish

    # Compute A_row = A + i*m
    movq    %r10, %r11
    imulq   %r12, %r11
    leaq    (%r14,%r11,8), %r11   # r11 = &A[i*m]

    # Initialize q[i] = 0.0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rbx,%r10,8)

    # r_i = r[i]
    movsd   (%rdx,%r10,8), %xmm1
    vbroadcastsd %xmm1, %ymm1     # ymm1 = r_i replicated 4× (double)

    # Main inner loop (vector 4 doubles at a time)
    xorl    %ecx, %ecx            # j = 0
    movq    %r12, %r8
    andq    $-4, %r8              # m4 = m & ~3

    vxorpd  %ymm0, %ymm0, %ymm0   # vector q accumulator (4 lanes)

.Lvec:
    cmpq    %r8, %rcx
    jge     .Lscalar

    vmovupd (%r11,%rcx,8), %ymm2   # A[i*m+j..j+3]

    # s[j..j+3] += r_i * A[...]
    vmovupd (%r15,%rcx,8), %ymm3
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%r15,%rcx,8)

    # q_acc += A[...] * p[j..j+3]
    vmovupd (%rax,%rcx,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    addq    $4, %rcx
    jmp     .Lvec

.Lscalar:
    cmpq    %r12, %rcx
    jge     .Lreduce

    movsd   (%r11,%rcx,8), %xmm2   # A[i*m+j]
    movsd   (%rax,%rcx,8), %xmm3   # p[j]

    # s[j] += r_i * A[i*m+j]
    movsd   (%r15,%rcx,8), %xmm4
    movapd  %xmm1, %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%r15,%rcx,8)

    # q_scalar += A * p
    mulsd   %xmm3, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0   # adds to lowest lane of ymm0

    incq    %rcx
    jmp     .Lscalar

.Lreduce:
    # Sum the 4 lanes of ymm0 + the scalar accumulation (already in low lane)
    vperm2f128 $1, %ymm0, %ymm0, %ymm1   # ymm1 = high 128 bits (lanes 2,3)
    vaddpd  %ymm1, %ymm0, %ymm0          # lanes 0+2, 1+3
    vpermilpd $1, %xmm0, %xmm1           # swap halves of xmm0
    vaddsd  %xmm1, %xmm0, %xmm0          # now low lane = total sum
    movsd   %xmm0, (%rbx,%r10,8)         # q[i] = total

    incq    %r10
    jmp     .Louter

.Lfinish:
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size bicg, .-bicg
