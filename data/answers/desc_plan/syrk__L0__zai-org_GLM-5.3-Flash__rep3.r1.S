# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes, for the lower triangle (j <= i) of the n x n row-major matrix C:
#   C[i*n+j] = beta * C[i*n+j]
#            + alpha * sum_{k=0}^{m-1} A[i*m+k] * A[j*m+k]
# Entries above the diagonal of C are left untouched.
#
# GNU assembler, AT&T syntax, x86-64 System V. Uses AVX (no FMA, no AVX-512).
#
# Fix over previous version: the scalar tail loop must not accumulate into
# xmm0 (the low half of the ymm0 accumulator), because every VEX-encoded
# 128-bit instruction zeroes bits 255:128 of its destination register.  That
# silently destroyed the s2/s3 partial sums produced by the 256-bit k loop
# whenever m % 4 != 0.  The tail now accumulates into a separate xmm3, which
# is added to the horizontally reduced dot product afterwards.

    .text
    .globl syrk
syrk:
    # Save callee-saved registers used by the routine.
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp            # keep stack 16-byte aligned (leaf, but tidy)

    # Argument movement.
    mov     %rdi, %r14          # r14 = n
    mov     %rsi, %r15          # r15 = m
    mov     %rdx, %rbx          # rbx = C
    mov     %rcx, %r12          # r12 = A
    vmovapd %xmm0, %xmm6        # xmm6 = alpha (held for whole function)
    vmovapd %xmm1, %xmm7        # xmm7 = beta  (held for whole function)

    # Outer loop over rows i = 0 .. n-1.
    xor     %r13, %r13          # r13 = i
.Li_loop:
    # r10 = AiPtr = A + i*m*8  (base of row i of A; copied per j)
    mov     %r13, %rax
    imul    %r15, %rax          # i * m
    shl     $3, %rax            # * 8 bytes
    lea     (%r12,%rax,1), %r10

    # r11 = CrowBase = C + i*n*8  (base of row i of C)
    mov     %r13, %rax
    imul    %r14, %rax          # i * n
    shl     $3, %rax
    lea     (%rbx,%rax,1), %r11

    # Inner loop over columns j = 0 .. i (i+1 iterations).
    xor     %rbp, %rbp          # rbp = j
.Lj_loop:
    # r8 = AjPtr = A + j*m*8  (base of row j of A)
    mov     %rbp, %rax
    imul    %r15, %rax          # j * m
    shl     $3, %rax
    lea     (%r12,%rax,1), %r8

    mov     %r10, %r9           # r9 = walking pointer over A row i
                                # (r10 keeps the row-i base for the next j)

    vxorpd  %ymm0, %ymm0, %ymm0 # ymm0 = 4-lane dot accumulator
    vxorpd  %xmm3, %xmm3, %xmm3 # xmm3 = scalar tail accumulator (separate
                                # from ymm0! a VEX-128 op on ymm0's low half
                                # would zero its upper 128 bits and destroy
                                # the vector partial sums)

    # ---- k vector loop: floor(m/4) chunks of 4 doubles ----
    mov     %r15, %rcx
    shr     $2, %rcx            # rcx = m >> 2
    jz      .Lk_tail            # no full chunks (covers m < 4 and small m)
.Lk_vec:
    vmovupd (%r9), %ymm1        # A[i][k .. k+3]
    vmovupd (%r8), %ymm2        # A[j][k .. k+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $32, %r9
    add     $32, %r8
    dec     %rcx
    jnz     .Lk_vec

    # ---- k scalar tail: m & 3 remaining elements, into xmm3 ----
.Lk_tail:
    mov     %r15, %rcx
    and     $3, %rcx
    jz      .Lreduce
.Lk_scalar:
    vmovsd  (%r9), %xmm1        # A[i][k]
    vmovsd  (%r8), %xmm2        # A[j][k]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    add     $8, %r9
    add     $8, %r8
    dec     %rcx
    jnz     .Lk_scalar

    # ---- horizontal reduction of ymm0 to a scalar dot product ----
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [s2, s3]
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = [s0+s2, s1+s3]
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 = [s1+s3, s1+s3]
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0 = (s0+s2) + (s1+s3)
    vaddsd  %xmm3, %xmm0, %xmm0     # add scalar tail part (0 if tail empty)

    # ---- update C[i*n+j] = alpha*dot + beta*C[i*n+j] ----
    vmulsd  %xmm6, %xmm0, %xmm0     # dot * alpha
    vmovsd  (%r11,%rbp,8), %xmm2    # C[i*n+j]
    vmulsd  %xmm7, %xmm2, %xmm2     # * beta
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rbp,8)    # store only at j <= i; the only store
                                    # to C in the routine, so the upper
                                    # triangle is never modified

    inc     %rbp
    cmp     %r13, %rbp
    jle     .Lj_loop              # j <= i ?

    inc     %r13
    cmp     %r14, %r13
    jl      .Li_loop              # i < n ?

    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
