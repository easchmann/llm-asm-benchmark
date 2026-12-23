# jacobi1d(long tsteps, long n, double *A, double *B)
#
# Per timestep:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for i = 1 .. n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for i = 1 .. n-2
# Boundary elements A[0], A[n-1], B[0], B[n-1] are never written.
#
# The B update completes fully (using the original A) before the A update
# starts (using the freshly written B), matching the sequential semantics.
#
# Vector strategy (AVX, 4 doubles per vector iteration; AVX2 not required):
#   Full 4-element groups are handled with 256-bit unaligned loads/stores.
#   Remaining 1..3 interior elements are handled with scalar double math.
#   Interior element i (1-based stencil index) corresponds to a full-vector
#   group starting at A[4k] / storing to B[4k+1], so the scalar tail loop
#   can simply continue with the same pointer state (this also works when
#   the vector loop runs zero iterations, i.e. f == 0).

    .section .rodata
    .align 8
.Lc_three:
    .double 3.0

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B

    # m = n - 2  (number of interior elements), guaranteed >= 1
    lea r8, -2(%rsi)

    # r9 = f = m >> 2      (number of full 4-element vector groups)
    mov r9, r8
    shr r9, 2

    # r10 = rem = m & 3    (scalar tail element count)
    mov r10, r8
    and r10, 3

    # ymm15 = broadcast 3.0 (divisor, kept across all timesteps)
    vbroadcastsd ymm15, .Lc_three(%rip)

.Ltimestep:
    # ---------------- B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ----------------
    # Vector part: loads A[4k .. 4k+3] (+shifted), stores B[4k+1 .. 4k+4]
    mov rax, r9              # vector iteration counter
    mov rsi, rdx             # pA = A           (A[4k])
    lea r11, 8(%rcx)         # pB = B + 1       (B[4k+1])
.Lbvec:
    vmovupd ymm0, (%rsi)     # A[4k .. 4k+3]
    vmovupd ymm1, 8(%rsi)    # A[4k+1 .. 4k+4]
    vmovupd ymm2, 16(%rsi)   # A[4k+2 .. 4k+5]
    vaddpd ymm0, ymm0, ymm1
    vaddpd ymm0, ymm0, ymm2
    vdivpd ymm0, ymm0, ymm15
    vmovupd (%r11), ymm0
    add rsi, 32
    add r11, 32
    dec rax
    jnz .Lbvec

    # Scalar tail (1..3 elements). Pointer state is already correct even
    # when f == 0: pA = A[0], pB = B[1].
    mov rax, r10
.Lbscal:
    movsd xmm0, (%rsi)
    movsd xmm1, 8(%rsi)
    movsd xmm2, 16(%rsi)
    addsd xmm0, xmm1
    addsd xmm0, xmm2
    divsd xmm0, xmm15
    movsd (%r11), xmm0
    add rsi, 8
    add r11, 8
    dec rax
    jnz .Lbscal

    # ---------------- A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ----------------
    mov rax, r9
    mov rsi, rcx             # pB = B           (B[4k])
    lea r11, 8(%rdx)         # pA = A + 1       (A[4k+1])
.Lavec:
    vmovupd ymm0, (%rsi)
    vmovupd ymm1, 8(%rsi)
    vmovupd ymm2, 16(%rsi)
    vaddpd ymm0, ymm0, ymm1
    vaddpd ymm0, ymm0, ymm2
    vdivpd ymm0, ymm0, ymm15
    vmovupd (%r11), ymm0
    add rsi, 32
    add r11, 32
    dec rax
    jnz .Lavec

    mov rax, r10
.Lascal:
    movsd xmm0, (%rsi)
    movsd xmm1, 8(%rsi)
    movsd xmm2, 16(%rsi)
    addsd xmm0, xmm1
    addsd xmm0, xmm2
    divsd xmm0, xmm15
    movsd (%r11), xmm0
    add rsi, 8
    add r11, 8
    dec rax
    jnz .Lascal

    dec rdi
    jnz .Ltimestep

    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d
