    .text
    .globl  bicg
    .type   bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# a = rdi, n = rsi, A = rdx, s = rcx, q = r8, p = r9, r = 8(%rsp)

bicg:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load r pointer from stack (after 5 pushes, offset is 8 + 5*8 = 48)
    movq    48(%rsp), %r10          # r

    # Preserve arguments in callee-saved registers
    movq    %rdi, %r12              # m
    movq    %rsi, %r13              # n
    movq    %rdx, %r14              # A
    movq    %rcx, %r15              # s
    movq    %r8,  %rbx              # q
    # p remains in r9

    # ---------- Initialize s[0..m-1] = 0.0 ----------
    xorl    %r8d, %r8d              # j = 0
    movq    %r12, %rcx              # remaining = m
    vxorpd  %ymm0, %ymm0, %ymm0     # zero vector

.Lzero_vec:
    cmpq    $4, %rcx
    jb      .Lzero_rem
    vmovupd %ymm0, (%r15,%r8,8)
    addq    $4, %r8
    subq    $4, %rcx
    jmp     .Lzero_vec

.Lzero_rem:
    testq   %rcx, %rcx
    jz      .Lzero_done
.Lzero_single:
    movsd   %xmm0, (%r15,%r8,8)
    incq    %r8
    decq    %rcx
    jnz     .Lzero_single
.Lzero_done:

    # ---------- Outer loop over i = 0 .. n-1 ----------
    xorl    %r11d, %r11d            # i = 0
.Louter:
    cmpq    %r13, %r11
    jge     .Ldone

    # Broadcast r[i] to ymm5
    vbroadcastsd (%r10,%r11,8), %ymm5

    # Zero partial sums
    vxorpd  %ymm0, %ymm0, %ymm0     # vector q accumulator
    vxorpd  %xmm8, %xmm8, %xmm8     # scalar q accumulator (for remainder)

    # row base = A + i*m
    movq    %r11, %rax
    imulq   %r12, %rax
    leaq    (%r14,%rax,8), %rsi     # rsi = &A[i*m]

    # inner loop: j = 0
    xorl    %r8d, %r8d              # j = 0
    movq    %r12, %rcx              # remaining = m

    # Vectorized loop (4 doubles at a time)
    cmpq    $4, %rcx
    jb      .Linner_rem
.Linner_vec:
    movq    %r8, %rdx
    # Load A[i*m+j]
    leaq    (%rsi,%rdx,8), %rax
    vmovupd (%rax), %ymm2           # a[0..3]

    # Load p[j]
    leaq    (%r9,%rdx,8), %rcx
    vmovupd (%rcx), %ymm3           # p[0..3]

    # q accumulator += a * p
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    # s[j] += r[i] * a
    vmulpd  %ymm5, %ymm2, %ymm4     # r[i] * a
    leaq    (%r15,%rdx,8), %rcx
    vmovupd (%rcx), %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx)

    # Advance j by 4
    addq    $4, %r8
    movq    %r12, %rcx
    subq    %r8, %rcx
    cmpq    $4, %rcx
    jge     .Linner_vec

.Linner_rem:
    # Scalar remainder
    testq   %rcx, %rcx
    jz      .Linner_done
.Linner_scalar:
    movq    %r8, %rdx
    # Load a = A[i*m+j]
    movsd   (%rsi,%rdx,8), %xmm1

    # q accumulator += a * p[j]
    movsd   (%r9,%rdx,8), %xmm2
    movapd  %xmm1, %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm8

    # s[j] += r[i] * a
    mulsd   %xmm5, %xmm1            # r[i] * a
    addsd   %xmm1, (%r15,%rdx,8)

    incq    %r8
    decq    %rcx
    jnz     .Linner_scalar
.Linner_done:

    # Reduce vector accumulator and add scalar remainder
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # [a0+a2, a1+a3]
    vmovhlps %xmm0, %xmm0, %xmm1    # high element
    addsd   %xmm1, %xmm0            # total sum in low lane
    addsd   %xmm0, %xmm8            # add scalar remainder
    movsd   %xmm8, (%rbx,%r11,8)    # q[i] = total

    incq    %r11
    jmp     .Louter

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   bicg, .-bicg
