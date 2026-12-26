# gemver  (x86-64, System V AMD64 ABI, GNU assembler / AT&T syntax)
#
# void gemver(long n, double alpha, double beta,
#             double *A, const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z);
#
#   A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
#   x[i]    = x[i] + beta * sum_j A[j][i]*y[j]
#   x[i]    = x[i] + z[i]
#   w[i]    = w[i] + alpha * sum_j A[i][j]*x[j]
#
# Only SSE2 scalar, AVX (256-bit) and plain x86-64 integer instructions are
# used; no calls are made.

        .text
        .globl  gemver
        .type   gemver, @function

gemver:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp               # alpha / beta (for broadcasting)

        movsd   %xmm0, 0(%rsp)          # alpha
        movsd   %xmm1, 8(%rsp)          # beta
        vbroadcastsd 0(%rsp), %ymm10    # ymm10 = alpha x 4
        vbroadcastsd 8(%rsp), %ymm11    # ymm11 = beta  x 4

        movq    %rdi, %rbp              # n
        movq    %rsi, %r12              # A
        movq    %rdx, %r13              # u1
        movq    %rcx, %r15              # v1
        movq    %r8,  %r14              # u2
        movq    %r9,  %rbx              # v2

        # ------------------------------------------------------------------
        # phase 1:  A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
        # ------------------------------------------------------------------
        xorq    %r9, %r9                # i = 0
        movq    %r12, %rax              # row pointer
.Lrow1:
        cmpq    %rbp, %r9
        jge     .Lphase2

        vbroadcastsd (%r13,%r9,8), %ymm4        # u1[i]
        vbroadcastsd (%r14,%r9,8), %ymm5        # u2[i]

        xorq    %rcx, %rcx              # j = 0
        movq    %rbp, %rdx
        shrq    $2, %rdx                # n / 4
        jz      .Ltail1
.Lvec1:
        vmovupd (%rax,%rcx,8), %ymm0            # A[i][j..j+3]
        vmovupd (%r15,%rcx,8), %ymm1            # v1[j..j+3]
        vmulpd  %ymm4, %ymm1, %ymm1             # u1[i]*v1[j..]
        vaddpd  %ymm1, %ymm0, %ymm0             # A + u1*v1
        vmovupd (%rbx,%rcx,8), %ymm1            # v2[j..j+3]
        vmulpd  %ymm5, %ymm1, %ymm1             # u2[i]*v2[j..]
        vaddpd  %ymm1, %ymm0, %ymm0             # + u2*v2
        vmovupd %ymm0, (%rax,%rcx,8)
        addq    $4, %rcx
        decq    %rdx
        jnz     .Lvec1
.Ltail1:
        movq    %rbp, %rdx
        andq    $3, %rdx                        # n % 4
        je      .Lnext1
.Lsca1:
        movsd   (%rax,%rcx,8), %xmm0
        movsd   (%r15,%rcx,8), %xmm1
        mulsd   %xmm4, %xmm1
        addsd   %xmm1, %xmm0
        movsd   (%rbx,%rcx,8), %xmm1
        mulsd   %xmm5, %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, (%rax,%rcx,8)
        incq    %rcx
        decq    %rdx
        jnz     .Lsca1
.Lnext1:
        incq    %r9
        leaq    (%rax,%rbp,8), %rax             # next row (stride n doubles)
        jmp     .Lrow1

        # ------------------------------------------------------------------
        # phase 2+3:  x[i] = x[i] + beta * sum_j A[j][i]*y[j] + z[i]
        # blocked over 32 columns at a time
        # ------------------------------------------------------------------
.Lphase2:
        movq    80(%rsp), %r10          # x
        movq    88(%rsp), %rsi          # y
        movq    96(%rsp), %rdi          # z
        xorq    %r9, %r9                # i0 = 0
        movq    %rbp, %r11              # columns left
.Lblk:
        cmpq    $32, %r11
        jb      .Ltail2

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %ymm8, %ymm8, %ymm8
        vxorpd  %ymm9, %ymm9, %ymm9

        leaq    (%r12,%r9,8), %rax      # &A[0][i0]
        xorq    %rcx, %rcx              # j = 0
.Lj2:
        vbroadcastsd (%rsi,%rcx,8), %ymm12      # y[j]
        vmulpd  0(%rax),   %ymm12, %ymm13
        vaddpd  %ymm13, %ymm0, %ymm0
        vmulpd  32(%rax),  %ymm12, %ymm13
        vaddpd  %ymm13, %ymm1, %ymm1
        vmulpd  64(%rax),  %ymm12, %ymm13
        vaddpd  %ymm13, %ymm2, %ymm2
        vmulpd  96(%rax),  %ymm12, %ymm13
        vaddpd  %ymm13, %ymm3, %ymm3
        vmulpd  128(%rax), %ymm12, %ymm13
        vaddpd  %ymm13, %ymm6, %ymm6
        vmulpd  160(%rax), %ymm12, %ymm13
        vaddpd  %ymm13, %ymm7, %ymm7
        vmulpd  192(%rax), %ymm12, %ymm13
        vaddpd  %ymm13, %ymm8, %ymm8
        vmulpd  224(%rax), %ymm12, %ymm13
        vaddpd  %ymm13, %ymm9, %ymm9
        leaq    (%rax,%rbp,8), %rax     # next row: stride n doubles
        incq    %rcx
        cmpq    %rbp, %rcx
        jb      .Lj2

        # x[i0+k] = x[i0+k] + beta*acc + z[i0+k]
        vmulpd  %ymm11, %ymm0, %ymm0
        vmulpd  %ymm11, %ymm1, %ymm1
        vmulpd  %ymm11, %ymm2, %ymm2
        vmulpd  %ymm11, %ymm3, %ymm3
        vmulpd  %ymm11, %ymm6, %ymm6
        vmulpd  %ymm11, %ymm7, %ymm7
        vmulpd  %ymm11, %ymm8, %ymm8
        vmulpd  %ymm11, %ymm9, %ymm9

        vmovupd 0(%r10),   %ymm12
        vaddpd  %ymm0, %ymm12, %ymm12
        vaddpd  0(%rdi),   %ymm12, %ymm12
        vmovupd %ymm12, 0(%r10)

        vmovupd 32(%r10),  %ymm12
        vaddpd  %ymm1, %ymm12, %ymm12
        vaddpd  32(%rdi),  %ymm12, %ymm12
        vmovupd %ymm12, 32(%r10)

        vmovupd 64(%r10),  %ymm12
        vaddpd  %ymm2, %ymm12, %ymm12
        vaddpd  64(%rdi),  %ymm12, %ymm12
        vmovupd %ymm12, 64(%r10)

        vmovupd 96(%r10),  %ymm12
        vaddpd  %ymm3, %ymm12, %ymm12
        vaddpd  96(%rdi),  %ymm12, %ymm12
        vmovupd %ymm12, 96(%r10)

        vmovupd 128(%r10), %ymm12
        vaddpd  %ymm6, %ymm12, %ymm12
        vaddpd  128(%rdi), %ymm12, %ymm12
        vmovupd %ymm12, 128(%r10)

        vmovupd 160(%r10), %ymm12
        vaddpd  %ymm7, %ymm12, %ymm12
        vaddpd  160(%rdi), %ymm12, %ymm12
        vmovupd %ymm12, 160(%r10)

        vmovupd 192(%r10), %ymm12
        vaddpd  %ymm8, %ymm12, %ymm12
        vaddpd  192(%rdi), %ymm12, %ymm12
        vmovupd %ymm12, 192(%r10)

        vmovupd 224(%r10), %ymm12
        vaddpd  %ymm9, %ymm12, %ymm12
        vaddpd  224(%rdi), %ymm12, %ymm12
        vmovupd %ymm12, 224(%r10)

        addq    $32, %r9
        addq    $256, %r10
        addq    $256, %rdi
        subq    $32, %r11
        jmp     .Lblk

        # remaining (< 32) columns, scalar
.Ltail2:
        testq   %r11, %r11
        jz      .Lphase4
.Ltaili2:
        xorpd   %xmm2, %xmm2
        leaq    (%r12,%r9,8), %rax      # &A[0][i]
        xorq    %rcx, %rcx              # j
.Ltailj2:
        movsd   (%rax), %xmm3
        mulsd   (%rsi,%rcx,8), %xmm3    # A[j][i]*y[j]
        addsd   %xmm3, %xmm2
        leaq    (%rax,%rbp,8), %rax     # next row: stride n doubles
        incq    %rcx
        cmpq    %rbp, %rcx
        jb      .Ltailj2
        mulsd   %xmm11, %xmm2           # beta * sum
        addsd   (%r10), %xmm2           # + x[i]
        addsd   (%rdi), %xmm2           # + z[i]
        movsd   %xmm2, (%r10)
        incq    %r9
        addq    $8, %r10
        addq    $8, %rdi
        decq    %r11
        jnz     .Ltaili2

        # ------------------------------------------------------------------
        # phase 4:  w[i] = w[i] + alpha * sum_j A[i][j]*x[j]
        # ------------------------------------------------------------------
.Lphase4:
        movq    72(%rsp), %rdi          # w
        movq    80(%rsp), %r10          # x
        xorq    %r9, %r9                # i = 0
        movq    %r12, %rax              # &A[i][0]
.Lrow4:
        cmpq    %rbp, %r9
        jge     .Ldone

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4     # scalar tail accumulator

        movq    %r10, %rsi              # x pointer
        movq    %rbp, %rcx              # j left
.Lv16:
        cmpq    $16, %rcx
        jb      .Lv4
        vmovupd 0(%rax),   %ymm5
        vmulpd  0(%rsi),   %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmovupd 32(%rax),  %ymm5
        vmulpd  32(%rsi),  %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmovupd 64(%rax),  %ymm5
        vmulpd  64(%rsi),  %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd 96(%rax),  %ymm5
        vmulpd  96(%rsi),  %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    $128, %rax
        addq    $128, %rsi
        subq    $16, %rcx
        jmp     .Lv16
.Lv4:
        cmpq    $4, %rcx
        jb      .Lsca4
        vmovupd (%rax), %ymm5
        vmulpd  (%rsi), %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        addq    $32, %rax
        addq    $32, %rsi
        subq    $4, %rcx
        jmp     .Lv4
.Lsca4:
        testq   %rcx, %rcx
        je      .Lacc4
        movsd   (%rax), %xmm5
        mulsd   (%rsi), %xmm5
        addsd   %xmm5, %xmm4
        addq    $8, %rax
        addq    $8, %rsi
        decq    %rcx
        jmp     .Lsca4
.Lacc4:
        vextractf128 $1, %ymm0, %xmm5
        vaddpd  %xmm5, %xmm0, %xmm0
        vextractf128 $1, %ymm1, %xmm5
        vaddpd  %xmm5, %xmm1, %xmm1
        vextractf128 $1, %ymm2, %xmm5
        vaddpd  %xmm5, %xmm2, %xmm2
        vextractf128 $1, %ymm3, %xmm5
        vaddpd  %xmm5, %xmm3, %xmm3
        vaddpd  %xmm0, %xmm1, %xmm0
        vaddpd  %xmm2, %xmm3, %xmm2
        vaddpd  %xmm0, %xmm2, %xmm0
        vaddpd  %xmm4, %xmm0, %xmm0     # add scalar tail
        movhlps %xmm0, %xmm5
        addsd   %xmm5, %xmm0            # horizontal sum
        mulsd   %xmm10, %xmm0           # alpha * sum
        addsd   (%rdi), %xmm0           # + w[i]
        movsd   %xmm0, (%rdi)
        incq    %r9
        addq    $8, %rdi
        jmp     .Lrow4

.Ldone:
        vzeroupper
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits
