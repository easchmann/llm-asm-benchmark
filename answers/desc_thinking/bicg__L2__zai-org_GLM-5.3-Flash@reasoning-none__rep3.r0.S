# --------------------------------------------------------------------------
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
#   s = A^T r    s[j] = sum_i A[i*m+j] * r[i]     j = 0 .. m-1
#   q = A p      q[i] = sum_j A[i*m+j] * p[j]     i = 0 .. n-1
#
# A is an n x m row-major matrix. s and q are pure outputs (s is zeroed here).
# One pass over the rows of A computes both: per row i it does
#   q[i] = dot(A[i][:], p)   and   s[:] += r[i] * A[i][:].
#
# GNU as, AT&T syntax, System V AMD64 ABI.
#
# argument map on entry:
#   m -> %rdi   n -> %rsi   A -> %rdx   s -> %rcx   q -> %r8   p -> %r9
#   r -> 8(%rsp)  (7th argument, on the stack)
#
# internal register map:
#   %rbx = m            %r12 = n           %r13 = A (running row base)
#   %r15 = r (running)  %r8  = q (running) %r9  = p base  %rcx = s base
#   %r10 = doubles covered by vector loop (m & ~3)
#   %r11 = column index j
#   %ymm15 = broadcast r[i]     %ymm1 = q accumulator (vector part)
#   %ymm2/%ymm3/%ymm4 = A / p / scratch      %xmm3 = scalar tail accumulator
# --------------------------------------------------------------------------

        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        endbr64

        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r15

        movq    %rdi, %rbx              # %rbx = m
        movq    %rsi, %r12              # %r12 = n
        movq    %rdx, %r13              # %r13 = A, base of current row
        movq    40(%rsp), %r15          # %r15 = r  (stack argument)

        movq    %rbx, %r10
        andq    $-4, %r10               # %r10 = m & ~3 (vector part length)

        testq   %rbx, %rbx              # m == 0 -> nothing to do
        je      .Ldone

        # ---------------- zero s[0..m-1] ----------------
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax
.Lzero_vec:
        cmpq    %r10, %rax
        jae     .Lzero_tail
        vmovupd %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lzero_vec
.Lzero_tail:
        cmpq    %rbx, %rax
        jae     .Lrows
        movq    $0, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lzero_tail

.Lrows:
        testq   %r12, %r12              # n == 0 -> only s needs zeroing
        je      .Ldone

        # ---------------- one pass over the rows of A ----------------
.Lrow:
        vbroadcastsd (%r15), %ymm15     # ymm15 = r[i]
        vxorpd  %ymm1, %ymm1, %ymm1     # ymm1  = q[i] accumulator (vector part)
        vxorpd  %xmm3, %xmm3, %xmm3     # xmm3  = q[i] accumulator (tail part)
        xorl    %r11d, %r11d            # j = 0

.Lvec:                                  # blocks of 4 doubles
        cmpq    %r10, %r11
        jae     .Ltail
        vmovupd (%r13,%r11,8), %ymm2    # a   = A[i][j..j+3]
        vmovupd (%r9,%r11,8),  %ymm3    # p_j = p[j..j+3]
        vmulpd  %ymm3, %ymm2, %ymm4     # a * p_j
        vaddpd  %ymm4, %ymm1, %ymm1     # qacc += a * p_j
        vmulpd  %ymm15, %ymm2, %ymm4    # r_i * a
        vaddpd  (%rcx,%r11,8), %ymm4, %ymm4
        vmovupd %ymm4, (%rcx,%r11,8)    # s[j..j+3] += r_i * a
        addq    $4, %r11
        jmp     .Lvec

.Ltail:                                 # remaining 0..3 columns, scalar
        cmpq    %rbx, %r11
        jae     .Lrowend
        vmovsd  (%r13,%r11,8), %xmm6          # a = A[i][j]
        vmulsd  (%r9,%r11,8), %xmm6, %xmm2    # a * p[j]
        vaddsd  %xmm2, %xmm3, %xmm3           # qacc += a * p[j]
        vmulsd  %xmm15, %xmm6, %xmm2          # a * r_i
        vaddsd  (%rcx,%r11,8), %xmm2, %xmm2   # + s[j]
        vmovsd  %xmm2, (%rcx,%r11,8)          # s[j] += r_i * a
        incq    %r11
        jmp     .Ltail

.Lrowend:                               # q[i] = horizontal sum of ymm1 + tail
        vextractf128 $1, %ymm1, %xmm0
        vaddpd  %xmm0, %xmm1, %xmm0     # lane pairs summed: (l0+l2, l1+l3)
        vhaddpd %xmm0, %xmm0, %xmm0     # low lane = grand total
        vaddsd  %xmm3, %xmm0, %xmm0     # add scalar tail part
        vmovsd  %xmm0, (%r8)            # q[i] = total

        leaq    (%r13,%rbx,8), %r13     # advance A to next row (i*m doubles)
        addq    $8, %r8                 # next element of q
        addq    $8, %r15                # next element of r
        decq    %r12
        jnz     .Lrow

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
