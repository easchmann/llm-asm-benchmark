# ============================================================================
# void heat3d(long tsteps, long n, double *A, double *B);
#
# GNU as, AT&T syntax, x86-64 Linux / System V AMD64 ABI.
#
# A and B are n x n x n arrays of doubles stored row-major with the last index
# fastest: element (i,j,k) lives at byte offset 8*((i*n + j)*n + k).
#
# One "step" is two sweeps over the interior region 1 <= i,j,k <= n-2:
#   sweep 0:  B_int <- stencil(A)
#   sweep 1:  A_int <- stencil(B)
#   stencil(x)_ijk = x_ijk
#                  + 0.125*( x_{i+1,j,k} - 2*x_ijk + x_{i-1,j,k} )
#                  + 0.125*( x_{i,j+1,k} - 2*x_ijk + x_{i,j-1,k} )
#                  + 0.125*( x_{i,j,k+1} - 2*x_ijk + x_{i,j,k-1} )
#
# Strategy
#   - Row-by-row over (i,j), walking the contiguous k direction with a
#     scalar SSE2/AVX inner loop.
#   - Two pointer words (src row, dst row) advance together; all six
#     neighbour planes are accessed with constant byte strides loaded once.
#   - The two sweeps are identical except for the roles of A and B, so the
#     body is literally duplicated and the roles are exchanged with an xchg.
#
# Frame layout (offsets relative to %rbp):
#   -40  .. -8  : saved callee-saved registers (r15, r14, r13, r12, rbx)
#   -48        : 8n         (byte stride between A[i][j] rows)
#   -56        : 8*n*n      (byte stride between A[i] planes)
#   -64        : n-1        (exclusive upper bound on i and j)
#   -72        : n-2        (k counter inside inner loop; also last valid k)
#   -80        : remaining tsteps
#
# Live registers while inside the k-loop:
#   rsi  -> &src[i][j][k]    (advances by 8 each k)
#   rdi  -> &dst[i][j][k]    (advances by 8 each k)
#   r8   =  +8n              r10  =  -8n
#   r9   =  +8nn             r11  =  -8nn
#   rdx  =  k counter (down from n-2)
#   rbx  =  i counter        rcx  =  j counter        (preserved)
#   rax  =  byte offset of (i,j,k=0) inside the source array
#   r14  =  byte offset of (i,0,k=0)
#   r12/r13 = src / dst base pointers for the current sweep
# ============================================================================

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $88, %rsp

    #  %rdi = tsteps   %rsi = n   %rdx = A   %rcx = B
    movq    %rdx, %r12              # r12 -> current "src" base (starts as A)
    movq    %rcx, %r13              # r13 -> current "dst" base (starts as B)

    # Derived constants (byte strides).
    leaq    (,%rsi,8), %rax
    movq    %rax, -48(%rbp)         # 8n
    imulq   %rsi, %rax
    movq    %rax, -56(%rbp)         # 8*n*n
    leaq    -1(%rsi), %rax
    movq    %rax, -64(%rbp)         # n-1  (i,j bound, exclusive)
    leaq    -2(%rsi), %rax
    movq    %rax, -72(%rbp)         # n-2  (k count / last valid k)
    movq    %rdi, -80(%rbp)         # tsteps remaining

    # Constants used for the i-/j- plane neighbours in the inner loop.
    movq    -48(%rbp), %r8          # +8n
    movq    -56(%rbp), %r9          # +8n
    movq    %r8, %r10
    negq    %r10                    # -8n
    movq    %r9, %r11
    negq    %r11                    # -8n

# ---------------------------------------------------------------------------
# Step loop
# ---------------------------------------------------------------------------
.Lstep:
    cmpq    $0, -80(%rbp)
    je      .Ldone

    # =================== Sweep 0: read r12, write r13 ===================
    movq    -56(%rbp), %r14        # base_i  = 8nn  (i = 1)
    movq    $1, %rbx               # i = 1
.L0_i:
    cmpq    -64(%rbp), %rbx
    jge     .L0_end

    movq    %r14, %rax
    addq    -48(%rbp), %rax        # base_ij = base_i + 8n (j = 1)
    movq    $1, %rcx               # j = 1
.L0_j:
    cmpq    -64(%rbp), %rcx
    jge     .L0_inext

    leaq    8(%r12, %rax), %rsi    # &src[i][j][1]
    leaq    8(%r13, %rax), %rdi    # &dst[i][j][1]
    movq    -72(%rbp), %rdx        # k iterations = n-2
.L0_k:
    vmovsd  -8(%rsi), %xmm1        # a(i,j,k-1)
    vmovsd   0(%rsi), %xmm2        # a(i,j,k)
    vmovsd   8(%rsi), %xmm3        # a(i,j,k+1)
    vmovsd  (%rsi, %r8),   %xmm4   # a(i,j+1,k)
    vmovsd  (%rsi, %r10),  %xmm5   # a(i,j-1,k)
    vmovsd  (%rsi, %r9),   %xmm6   # a(i+1,j,k)
    vmovsd  (%rsi, %r11),  %xmm7   # a(i-1,j,k)

    vsubsd  %xmm2, %xmm3, %xmm8    # a(k+1) - a
    vsubsd  %xmm1, %xmm2, %xmm12   # a      - a(k-1)
    vsubsd  %xmm12, %xmm8, %xmm8   # X

    vsubsd  %xmm2, %xmm4, %xmm12   # a(j+1) - a
    vsubsd  %xmm5, %xmm2, %xmm13   # a      - a(j-1)
    vsubsd  %xmm13, %xmm12, %xmm12 # Y

    vsubsd  %xmm2, %xmm6, %xmm13   # a(i+1) - a
    vsubsd  %xmm7, %xmm2, %xmm14   # a      - a(i-1)
    vsubsd  %xmm14, %xmm13, %xmm13 # Z

    vaddsd  %xmm12, %xmm8, %xmm8   # X + Y
    vaddsd  %xmm13, %xmm8, %xmm8   # X + Y + Z
    vmulsd  .Lc0125(%rip), %xmm8, %xmm8
    vaddsd  %xmm2, %xmm8, %xmm8
    vmovsd  %xmm8, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rdx
    jnz     .L0_k

.L0_jnext:
    addq    -48(%rbp), %rax
    incq    %rcx
    jmp     .L0_j

.L0_inext:
    addq    -56(%rbp), %r14
    incq    %rbx
    jmp     .L0_i
.L0_end:

    # Swap roles: r12 now = B (source), r13 = A (dest).
    xchgq   %r12, %r13

    # =================== Sweep 1: read r12 (B), write r13 (A) ==========
    movq    -56(%rbp), %r14
    movq    $1, %rbx
.L1_i:
    cmpq    -64(%rbp), %rbx
    jge     .L1_end

    movq    %r14, %rax
    addq    -48(%rbp), %rax
    movq    $1, %rcx
.L1_j:
    cmpq    -64(%rbp), %rcx
    jge     .L1_inext

    leaq    8(%r12, %rax), %rsi
    leaq    8(%r13, %rax), %rdi
    movq    -72(%rbp), %rdx
.L1_k:
    vmovsd  -8(%rsi), %xmm1
    vmovsd   0(%rsi), %xmm2
    vmovsd   8(%rsi), %xmm3
    vmovsd  (%rsi, %r8),   %xmm4
    vmovsd  (%rsi, %r10),  %xmm5
    vmovsd  (%rsi, %r9),   %xmm6
    vmovsd  (%rsi, %r11),  %xmm7

    vsubsd  %xmm2, %xmm3, %xmm8
    vsubsd  %xmm1, %xmm2, %xmm12
    vsubsd  %xmm12, %xmm8, %xmm8   # X

    vsubsd  %xmm2, %xmm4, %xmm12
    vsubsd  %xmm5, %xmm2, %xmm13
    vsubsd  %xmm13, %xmm12, %xmm12 # Y

    vsubsd  %xmm2, %xmm6, %xmm13
    vsubsd  %xmm7, %xmm2, %xmm14
    vsubsd  %xmm14, %xmm13, %xmm13 # Z

    vaddsd  %xmm12, %xmm8, %xmm8
    vaddsd  %xmm13, %xmm8, %xmm8
    vmulsd  .Lc0125(%rip), %xmm8, %xmm8
    vaddsd  %xmm2, %xmm8, %xmm8
    vmovsd  %xmm8, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rdx
    jnz     .L1_k

.L1_jnext:
    addq    -48(%rbp), %rax
    incq    %rcx
    jmp     .L1_j

.L1_inext:
    addq    -56(%rbp), %r14
    incq    %rbx
    jmp     .L1_i
.L1_end:

    # Restore the roles of A and B for the next step.
    xchgq   %r12, %r13

    decq    -80(%rbp)
    jmp     .Lstep

.Ldone:
    addq    $88, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.Lc0125:
    .double 0.125
