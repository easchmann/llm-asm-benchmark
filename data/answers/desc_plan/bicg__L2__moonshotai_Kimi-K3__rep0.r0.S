# bicg: s = A^T r ; q = A p
#   void bicg(long m, long n, const double *A, double *s, double *q,
#             const double *p, const double *r)
#
# System V AMD64 argument registers:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r (on entry)
#
# Register plan:
#   rdi = m (never modified)
#   rsi = n (never modified)
#   rdx = running row pointer into A, advanced by m*8 each row
#   rcx = s, r8 = q, r9 = p (bases, never modified)
#   r11 = r base (loaded from the stack before the push)
#   r10 = row index i
#   rbx = m4 = m rounded down to a multiple of 4 (callee-saved; pushed)
#   rax = column index j (element index, reused by every loop)
#   ymm0 = all zeros (for zeroing s)
#   ymm8 = broadcast r[i]
#   ymm9 = q vector accumulator (4 partial sums)
#   xmm10 = q scalar-tail accumulator
#   ymm1/ymm2/ymm3/xmm12 = scratch
#
# Only SSE2/AVX/AVX2 instructions are used (mul+add pairs, no FMA).

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        movq    8(%rsp), %r11           # r = 7th argument (must read before push)
        pushq   %rbx
        movq    %rdi, %rbx
        andq    $-4, %rbx               # rbx = m4 = m & -4 (vector bound)

        vxorpd  %ymm0, %ymm0, %ymm0     # zero register

# ---- Phase A: s[0..m-1] = 0 ----
        xorl    %eax, %eax
        cmpq    %rbx, %rax
        jae     1f
2:                                      # zero s in 4-wide chunks
        vmovupd %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        cmpq    %rbx, %rax
        jb      2b
1:
        cmpq    %rdi, %rax
        jae     3f
4:                                      # zero the m mod 4 tail elements
        vmovsd  %xmm0, (%rcx,%rax,8)
        addq    $1, %rax
        cmpq    %rdi, %rax
        jb      4b
3:

# ---- Phase B: fused row loop ----
        xorl    %r10d, %r10d            # i = 0
        cmpq    %rsi, %r10
        jae     .Ldone                  # n >= 1, but stay safe anyway

.Lrow:
        vbroadcastsd (%r11,%r10,8), %ymm8   # ymm8 = {r[i],r[i],r[i],r[i]} (AVX)
        vxorpd  %ymm9, %ymm9, %ymm9     # q vector accumulator = 0
        vxorpd  %xmm10, %xmm10, %xmm10  # q scalar accumulator = 0

        xorl    %eax, %eax              # j = 0
        cmpq    %rbx, %rax
        jae     .Ltail_check

.Lvec:                                  # --- 4-wide inner loop: j < m4 ---
        vmovupd (%rdx,%rax,8), %ymm1    # ymm1 = A[i][j..j+3]
        vmovupd (%r9,%rax,8), %ymm2     # ymm2 = p[j..j+3]
        vmulpd  %ymm1, %ymm2, %ymm2     # ymm2 = A[i][j]*p[j] ...
        vaddpd  %ymm2, %ymm9, %ymm9     # q accumulator += A*p
        vmovupd (%rcx,%rax,8), %ymm3    # ymm3 = s[j..j+3]
        vmulpd  %ymm8, %ymm1, %ymm1     # ymm1 = A[i][j..j+3] * r[i]
        vaddpd  %ymm1, %ymm3, %ymm3     # s[j] += A[i][j] * r[i]
        vmovupd %ymm3, (%rcx,%rax,8)
        addq    $4, %rax
        cmpq    %rbx, %rax
        jb      .Lvec

.Ltail_check:
        cmpq    %rdi, %rax
        jae     .Lrowend

.Ltail:                                 # --- scalar loop: m4 <= j < m ---
        vmovsd  (%rdx,%rax,8), %xmm1    # xmm1 = A[i][j]
        vmovsd  (%r9,%rax,8), %xmm2     # xmm2 = p[j]
        vmulsd  %xmm1, %xmm2, %xmm2     # xmm2 = A[i][j] * p[j]
        vaddsd  %xmm2, %xmm10, %xmm10   # q accumulator += A[i][j] * p[j]
        vmovsd  (%rcx,%rax,8), %xmm2    # xmm2 = s[j]
        vmulsd  %xmm8, %xmm1, %xmm1     # xmm1 = A[i][j] * r[i] (lane 0 of ymm8)
        vaddsd  %xmm1, %xmm2, %xmm2     # s[j] += A[i][j] * r[i]
        vmovsd  %xmm2, (%rcx,%rax,8)
        addq    $1, %rax
        cmpq    %rdi, %rax
        jb      .Ltail

.Lrowend:
# horizontal sum of ymm9 + scalar tail accumulator -> q[i]
        vextractf128 $1, %ymm9, %xmm12  # xmm12 = high 128 bits of ymm9
        vaddpd  %xmm12, %xmm9, %xmm9    # fold down to 2 lanes
        vunpckhpd %xmm9, %xmm9, %xmm12  # xmm12.low = xmm9.high
        vaddsd  %xmm12, %xmm9, %xmm9    # fold down to 1 lane
        vaddsd  %xmm10, %xmm9, %xmm9    # add scalar-tail contribution
        vmovsd  %xmm9, (%r8,%r10,8)     # q[i] = dot(A[i][:], p)

        leaq    (%rdx,%rdi,8), %rdx     # advance A row pointer by m*8 bytes
        addq    $1, %r10                # i++
        cmpq    %rsi, %r10
        jb      .Lrow

.Ldone:
        vzeroupper
        popq    %rbx
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
