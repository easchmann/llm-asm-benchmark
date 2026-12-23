# jacobi1d.S
#
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
#   repeat tsteps times:
#       for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
#       for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
#
# System V AMD64 ABI:
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
# Only caller-saved registers are used (no stack frame needed).
# AVX (256-bit) main loops with VEX scalar tails; no AVX-512.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

jacobi1d:
    vbroadcastsd .LC3(%rip), %ymm7    # ymm7 = 3.0 in all four lanes (kept whole function)
    leaq -1(%rsi), %r8                # r8 = n - 1   (loop bound: i < n-1  <=> i <= n-2)
    leaq -4(%rsi), %r9                # r9 = n - 4   (vector bound: i < n-4 <=> i+3 <= n-2)

.Louter:                              # do { ... } while (--tsteps != 0); tsteps >= 1 guaranteed

    # ------------------------------------------------------------------
    # Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i = 1 .. n-2
    # ------------------------------------------------------------------
    movl $1, %eax                     # i = 1
    cmpq %r9, %rax                    # signed: i < n-4 ?  (n-4 may be negative)
    jge .Lp1_tail_check

    .p2align 4
.Lp1_vec:                             # processes B[i], B[i+1], B[i+2], B[i+3]
    vmovupd -8(%rdx,%rax,8), %ymm0    # A[i-1 .. i+2]
    vaddpd   (%rdx,%rax,8), %ymm0, %ymm0   # + A[i .. i+3]   (keep C add order)
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0   # + A[i+1 .. i+4]
    vdivpd %ymm7, %ymm0, %ymm0        # / 3.0
    vmovupd %ymm0, (%rcx,%rax,8)      # store B[i .. i+3]
    addq $4, %rax                     # i += 4
    cmpq %r9, %rax
    jl .Lp1_vec

.Lp1_tail_check:
    cmpq %r8, %rax                    # i < n-1 ?
    jge .Lp2_start

    .p2align 4
.Lp1_tail:                            # 0..3 remaining elements
    vmovsd -8(%rdx,%rax,8), %xmm0     # A[i-1]
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0    # + A[i]
    vaddsd 8(%rdx,%rax,8), %xmm0, %xmm0    # + A[i+1]
    vdivsd %xmm7, %xmm0, %xmm0        # / 3.0
    vmovsd %xmm0, (%rcx,%rax,8)       # store B[i]
    addq $1, %rax                     # i += 1
    cmpq %r8, %rax
    jl .Lp1_tail

.Lp2_start:
    # ------------------------------------------------------------------
    # Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i = 1 .. n-2
    # ------------------------------------------------------------------
    movl $1, %eax                     # i = 1
    cmpq %r9, %rax
    jge .Lp2_tail_check

    .p2align 4
.Lp2_vec:                             # processes A[i], A[i+1], A[i+2], A[i+3]
    vmovupd -8(%rcx,%rax,8), %ymm0    # B[i-1 .. i+2]
    vaddpd   (%rcx,%rax,8), %ymm0, %ymm0   # + B[i .. i+3]
    vaddpd  8(%rcx,%rax,8), %ymm0, %ymm0   # + B[i+1 .. i+4]
    vdivpd %ymm7, %ymm0, %ymm0        # / 3.0
    vmovupd %ymm0, (%rdx,%rax,8)      # store A[i .. i+3]
    addq $4, %rax                     # i += 4
    cmpq %r9, %rax
    jl .Lp2_vec

.Lp2_tail_check:
    cmpq %r8, %rax                    # i < n-1 ?
    jge .Lstep_done

    .p2align 4
.Lp2_tail:
    vmovsd -8(%rcx,%rax,8), %xmm0     # B[i-1]
    vaddsd  (%rcx,%rax,8), %xmm0, %xmm0    # + B[i]
    vaddsd 8(%rcx,%rax,8), %xmm0, %xmm0    # + B[i+1]
    vdivsd %xmm7, %xmm0, %xmm0        # / 3.0
    vmovsd %xmm0, (%rdx,%rax,8)       # store A[i]
    addq $1, %rax                     # i += 1
    cmpq %r8, %rax
    jl .Lp2_tail

.Lstep_done:
    subq $1, %rdi                     # --tsteps
    jne .Louter

    vzeroupper                        # avoid AVX<->SSE transition penalty in caller
    ret
    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.LC3:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
