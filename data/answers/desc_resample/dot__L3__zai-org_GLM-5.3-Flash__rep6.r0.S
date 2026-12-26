# double dot(long n, const double *x, const double *y)
# Computes sum of x[i]*y[i] for i in [0, n).
# AT&T syntax, System V AMD64 ABI, GNU assembler.
# Uses AVX (256-bit). No AVX-512, no external calls.

.text
.globl dot
.type dot, @function
dot:
    # Register map (System V):
    #   rdi = n, rsi = x, rdx = y, return in xmm0
    #   r10 = n (kept), r8 = x, r9 = y, rcx = index i
    #   ymm1, ymm2 = vector accumulators
    #   ymm3, ymm4, ymm5 = temporaries

    vxorpd  %xmm0, %xmm0, %xmm0        # scalar tail accumulator = 0
    vxorpd  %ymm1, %ymm1, %ymm1        # vector accumulator 1 = 0
    vxorpd  %ymm2, %ymm2, %ymm2        # vector accumulator 2 = 0

    movq    %rdi, %r10                 # r10 = n
    movq    %rsi, %r8                  # r8 = x
    movq    %rdx, %r9                  # r9 = y
    xorl    %ecx, %ecx                 # i = 0

    # --- Main loop: 8 doubles (2 x 4-lane vectors) per iteration ---
.Lloop8:
    leaq    8(%rcx), %rax
    cmpq    %r10, %rax
    ja      .Lloop4                    # fewer than 8 elements left
    vmovupd (%r8,%rcx,8), %ymm3
    vmovupd (%r9,%rcx,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd 32(%r8,%rcx,8), %ymm3
    vmovupd 32(%r9,%rcx,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    addq    $8, %rcx
    jmp     .Lloop8

    # --- 4 doubles (one 4-lane vector) ---
.Lloop4:
    leaq    4(%rcx), %rax
    cmpq    %r10, %rax
    ja      .Ltail
    vmovupd (%r8,%rcx,8), %ymm3
    vmovupd (%r9,%rcx,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $4, %rcx
    jmp     .Lloop4

    # --- Scalar tail: 1 to 3 remaining elements ---
.Ltail:
    cmpq    %r10, %rcx
    jae     .Ldone
    vmovsd  (%r8,%rcx,8), %xmm3
    vmulsd  (%r9,%rcx,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    incq    %rcx
    jmp     .Ltail

    # --- Horizontal reduction of vector accumulators ---
.Ldone:
    vaddpd  %ymm2, %ymm1, %ymm1        # combine the two accumulators
    vextractf128 $1, %ymm1, %xmm3      # high 128-bit lane
    vaddpd  %xmm3, %xmm1, %xmm1        # sum lanes (2 doubles each)
    vhaddpd %xmm1, %xmm1, %xmm1        # pair-dot horizontal add
    vaddsd  %xmm1, %xmm0, %xmm0        # add scalar tail result
    vzeroupper
    ret

.size dot, .-dot
.section .note.GNU-stack,"",@progbits
