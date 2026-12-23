.text
.globl bicg
.type bicg, @function
bicg:
    # Prologue: save callee‑saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments into callee‑saved registers
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # s
    movq    48(%rsp), %rbx      # r (7th argument, after 5 pushes)
    # q remains in %r8, p remains in %r9

    # Precompute m*8 (bytes per row) in %r10
    movq    %r12, %r10
    salq    $3, %r10            # r10 = m * 8

    # Precompute vector loop byte limit: (m & ~3) * 8 in %rcx
    movq    %r12, %rcx
    andq    $-4, %rcx
    salq    $3, %rcx            # rcx = (m & ~3) * 8

    # ------------------------------------------------------------------
    # Zero the s array (length m)
    # ------------------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = 0
    xorq    %rax, %rax              # byte offset = 0
    testq   %rcx, %rcx
    jz      .Lzero_scalar_start
.Lzero_vec:
    vmovupd %ymm0, (%r15,%rax)      # store 4 zeros
    addq    $32, %rax
    cmpq    %rcx, %rax
    jne     .Lzero_vec
.Lzero_scalar_start:
    movq    %r12, %rdx
    andq    $3, %rdx                # remainder count (0..3)
    testq   %rdx, %rdx
    jz      .Louter_init
.Lzero_scalar:
    movq    $0, (%r15,%rax)
    addq    $8, %rax
    decq    %rdx
    jne     .Lzero_scalar

    # ------------------------------------------------------------------
    # Outer loop over rows i = 0 .. n-1
    # ------------------------------------------------------------------
.Louter_init:
    xorq    %rax, %rax              # i = 0
    movq    %r14, %r11              # row_ptr = A

.Louter_loop:
    # Broadcast r[i] to all lanes of ymm1
    vbroadcastsd (%rbx,%rax,8), %ymm1
    # Zero dot‑product accumulator (ymm2)
    vxorpd  %ymm2, %ymm2, %ymm2

    # Inner vector loop over columns (fused dot product + s update)
    xorq    %rdx, %rdx              # byte offset = 0
    testq   %rcx, %rcx
    jz      .Linner_scalar_start
.Linner_vec:
    vmovupd (%r11,%rdx), %ymm3          # load A[i][j..j+3]
    vmovupd (%r9,%rdx), %ymm4           # load p[j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm5         # ymm5 = A * p
    vaddpd  %ymm5, %ymm2, %ymm2         # dot accumulator +=
    vmovupd (%r15,%rdx), %ymm5          # load s[j..j+3] (reuse ymm5)
    vmulpd  %ymm1, %ymm3, %ymm6         # ymm6 = r[i] * A
    vaddpd  %ymm6, %ymm5, %ymm5         # s += r[i]*A
    vmovupd %ymm5, (%r15,%rdx)          # store updated s
    addq    $32, %rdx
    cmpq    %rcx, %rdx
    jne     .Linner_vec

    # Horizontal sum of ymm2 (4 partial sums) -> xmm2 (low 64 = sum)
.Linner_scalar_start:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2         # xmm2[63:0] = sum of 4 elements

    # Scalar remainder for columns (m & 3 elements)
    movq    %r12, %rdi
    andq    $3, %rdi                    # rem = m & 3
    testq   %rdi, %rdi
    jz      .Lstore_q
.Linner_scalar:
    movsd   (%r11,%rdx), %xmm5          # A_ij
    movsd   (%r9,%rdx), %xmm6           # p_j
    mulsd   %xmm5, %xmm6                # xmm6 = A_ij * p_j
    addsd   %xmm6, %xmm2                # dot +=

    movsd   (%r15,%rdx), %xmm6          # s_j
    mulsd   %xmm1, %xmm5                # xmm5 = r_i * A_ij
    addsd   %xmm5, %xmm6                # s_j += r_i * A_ij
    movsd   %xmm6, (%r15,%rdx)          # store s_j

    addq    $8, %rdx
    decq    %rdi
    jne     .Linner_scalar

.Lstore_q:
    vmovsd  %xmm2, (%r8,%rax,8)         # q[i] = dot product

    # Next row
    incq    %rax
    addq    %r10, %r11                  # row_ptr += m*8
    cmpq    %r13, %rax
    jne     .Louter_loop

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
.size bicg, .-bicg
