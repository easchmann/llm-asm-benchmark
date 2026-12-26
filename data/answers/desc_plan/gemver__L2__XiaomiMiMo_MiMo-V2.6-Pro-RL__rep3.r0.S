# ----------------------------------------------------------------------------
# gemver — x86-64 (System V ABI), GNU assembler, AT&T syntax
#
# void gemver(long n, double alpha, double beta,
#             double *A, const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z);
#
#   A := A  + u1*v1^T + u2*v2^T
#   x := x  + beta*A^T*y + z
#   w := w  + alpha*A*x
#
# Uses SSE2/AVX (no AVX-512), makes no calls, n >= 1 is a runtime value.
#
# Register plan (long lived):
#   r15 = n, r14 = A base, r13 = x base,
#   r12 = v1 base (loops 1-2) / w cursor (loop 3),
#   rbx = v2 base,
#   r9  = u1 cursor, r10 = u2 cursor, r11 = y cursor,
#   ymm15 = alpha x 4, ymm13 = beta x 4.
# Stack argument slots after the six pushes:
#   56(%rsp) = w, 64(%rsp) = x, 72(%rsp) = y, 80(%rsp) = z   (constant: leaf).
# ----------------------------------------------------------------------------

        .text
        .globl  gemver
        .type   gemver, @function
        .p2align 4
gemver:
        endbr64

        # ---- callee-saved registers ----------------------------------------
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # ---- home the arguments -------------------------------------------
        movq    %rdi, %r15              # n
        movq    %rsi, %r14              # A
        movq    %rcx, %r12              # v1
        movq    %r9,  %rbx              # v2   (r9 is re-copied before reuse)
        movq    %rdx, %r9               # u1
        movq    %r8,  %r10              # u2
        movq    64(%rsp), %r13          # x
        movq    72(%rsp), %r11          # y

        vbroadcastsd %xmm0, %ymm15      # alpha x 4
        vbroadcastsd %xmm1, %ymm13      # beta  x 4

# ============================================================================
# Loop 1 (fused):  for i:
#                     A[i][:] += u1[i]*v1[:] + u2[i]*v2[:]
#                     x[:]    += (beta * A[i][:]) * y[i]
# ============================================================================
        movq    %r14, %rdi              # A cursor (advances 8n bytes per row)
        movq    %r15, %rsi              # rows left

.Lrow1:
        movq    %r12, %rdx              # v1 cursor (reset each row)
        movq    %rbx, %rcx              # v2 cursor (reset each row)
        movq    %r13, %r8               # x  cursor (reset each row)
        vbroadcastsd (%r9),  %ymm10     # u1[i]
        vbroadcastsd (%r10), %ymm11     # u2[i]
        vbroadcastsd (%r11), %ymm12     # y[i]

        movq    %r15, %rbp
        shrq    $2, %rbp                # n >> 2 vector blocks
        testq   %rbp, %rbp
        je      .Ltail1_pre

        .p2align 4
.Lvec1:
        vmovupd (%rdi), %ymm0           # A[i][j..j+3]
        vmovupd (%rdx), %ymm1           # v1[j..]
        vmovupd (%rcx), %ymm2           # v2[j..]
        vmulpd  %ymm1, %ymm10, %ymm4    # u1[i]*v1[j..]
        vaddpd  %ymm4, %ymm0, %ymm4     # A + u1[i]*v1[j..]
        vmulpd  %ymm2, %ymm11, %ymm5    # u2[i]*v2[j..]
        vaddpd  %ymm5, %ymm4, %ymm4     # new A
        vmovupd %ymm4, (%rdi)           # store new A[i][j..]
        vmulpd  %ymm4, %ymm13, %ymm5    # beta * new A
        vmulpd  %ymm12, %ymm5, %ymm5    # * y[i]
        vmovupd (%r8), %ymm3            # x[j..]
        vaddpd  %ymm5, %ymm3, %ymm3     # x + beta*A*y[i]
        vmovupd %ymm3, (%r8)
        addq    $32, %rdi
        addq    $32, %rdx
        addq    $32, %rcx
        addq    $32, %r8
        decq    %rbp
        jnz     .Lvec1

.Ltail1_pre:
        movq    %r15, %rax
        andq    $3, %rax                # n & 3 remaining columns
        testq   %rax, %rax
        je      .Lrow1_end

        .p2align 4
.Ltail1:
        vmovsd  (%rdi), %xmm0           # A[i][j]
        vmovsd  (%rdx), %xmm1           # v1[j]
        vmulsd  %xmm1, %xmm10, %xmm1    # u1[i]*v1[j]
        vaddsd  %xmm1, %xmm0, %xmm0     # A + u1[i]*v1[j]
        vmovsd  (%rcx), %xmm2           # v2[j]
        vmulsd  %xmm2, %xmm11, %xmm2    # u2[i]*v2[j]
        vaddsd  %xmm2, %xmm0, %xmm0     # new A
        vmovsd  %xmm0, (%rdi)
        vmulsd  %xmm13, %xmm0, %xmm0    # beta * new A
        vmulsd  %xmm12, %xmm0, %xmm0    # * y[i]
        vmovsd  (%r8), %xmm3            # x[j]
        vaddsd  %xmm0, %xmm3, %xmm3
        vmovsd  %xmm3, (%r8)
        addq    $8, %rdi
        addq    $8, %rdx
        addq    $8, %rcx
        addq    $8, %r8
        decq    %rax
        jnz     .Ltail1

.Lrow1_end:
        addq    $8, %r9                 # next u1[i]
        addq    $8, %r10                # next u2[i]
        addq    $8, %r11                # next y[i]
        decq    %rsi
        jnz     .Lrow1

# ============================================================================
# Loop 2:  x[:] += z[:]
# ============================================================================
        movq    %r13, %rdx              # x cursor
        movq    80(%rsp), %rcx          # z
        movq    %r15, %rbp
        shrq    $2, %rbp
        testq   %rbp, %rbp
        je      .Ltail2_pre

        .p2align 4
.Lvec2:
        vmovupd (%rdx), %ymm0
        vmovupd (%rcx), %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx)
        addq    $32, %rdx
        addq    $32, %rcx
        decq    %rbp
        jnz     .Lvec2

.Ltail2_pre:
        movq    %r15, %rax
        andq    $3, %rax
        testq   %rax, %rax
        je      .Lloop3

        .p2align 4
.Ltail2:
        vmovsd  (%rdx), %xmm0
        vaddsd  (%rcx), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx)
        addq    $8, %rdx
        addq    $8, %rcx
        decq    %rax
        jnz     .Ltail2

# ============================================================================
# Loop 3:  w[i] += alpha * sum_j ( A[i][j] * x[j] )
# ============================================================================
.Lloop3:
        movq    %r14, %rdi              # A cursor restarts at the first row
        movq    56(%rsp), %r12          # w cursor (r12 no longer holds v1)
        movq    %r15, %rcx              # rows left

.Lrow3:
        movq    %r13, %rdx              # x cursor resets each row
        vxorpd  %ymm2, %ymm2, %ymm2    # accumulator 1 (4 lanes)
        vxorpd  %ymm3, %ymm3, %ymm3    # accumulator 2 (4 lanes)
        movq    %r15, %rbp
        shrq    $2, %rbp                # blocks of 4
        testq   %rbp, %rbp
        je      .Ltail3_pre

        testb   $1, %bpl                # odd blocks count -> drain one here
        je      .Lvec3
        vmovupd (%rdi), %ymm0
        vmovupd (%rdx), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm2, %ymm2
        addq    $32, %rdi
        addq    $32, %rdx
        decq    %rbp                    # blocks left is even (maybe 0)
        testq   %rbp, %rbp
        je      .Ltail3_pre

        .p2align 4
.Lvec3:
        vmovupd (%rdi), %ymm0
        vmovupd (%rdx), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm2, %ymm2
        vmovupd 32(%rdi), %ymm0
        vmovupd 32(%rdx), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm3, %ymm3
        addq    $64, %rdi
        addq    $64, %rdx
        subq    $2, %rbp
        jnz     .Lvec3

.Ltail3_pre:
        movq    %r15, %rax
        andq    $3, %rax                # remaining columns of the row
        vxorpd  %xmm4, %xmm4, %xmm4     # scalar tail accumulator
        testq   %rax, %rax
        je      .Lfold3

        .p2align 4
.Ltail3:
        vmovsd  (%rdi), %xmm0
        vmulsd  (%rdx), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm4, %xmm4
        addq    $8, %rdi
        addq    $8, %rdx
        decq    %rax
        jnz     .Ltail3

.Lfold3:
        # horizontal fold of the two 4-lane accumulators -> scalar dot
        vaddpd          %ymm3, %ymm2, %ymm2
        vextractf128    $1, %ymm2, %xmm0
        vaddpd          %xmm2, %xmm0, %xmm0      # 2 partial sums
        vshufpd         $1, %xmm0, %xmm0, %xmm1  # swap lanes
        vaddpd          %xmm1, %xmm0, %xmm0      # full dot
        vaddsd          %xmm4, %xmm0, %xmm0      # + tail
        vmulsd          %xmm15, %xmm0, %xmm0     # alpha * dot
        vmovsd          (%r12), %xmm1
        vaddsd          %xmm0, %xmm1, %xmm1      # w[i] + alpha*dot
        vmovsd          %xmm1, (%r12)

        addq    $8, %r12                # next w[i]
        decq    %rcx
        jnz     .Lrow3

# ============================================================================
# Epilogue
# ============================================================================
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
