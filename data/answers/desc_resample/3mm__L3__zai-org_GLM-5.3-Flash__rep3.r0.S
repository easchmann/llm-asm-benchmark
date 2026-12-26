# mm3(long ni, long nj, long nk, long nl, long nm,
#     double *E, const double *A, const double *B,
#     double *F, const double *C, const double *D, double *G)
#
# Computes G = (A*B) * (C*D), using E (ni x nj) for A*B and
# F (nj x nl) for C*D as scratch space.
#
# System V AMD64, GNU assembler (AT&T syntax), AVX (no AVX-512, no calls).

    .text
    .globl mm3
    .type mm3, @function

# -------------------------------------------------------------------------
# Macro MATMUL M, N, K, DSTP, LP, RP
#   Computes DSTP (an M x N matrix) = LP (M x K) * RP (K x N), row-major.
#   Clobbers: rax-free; uses rdi,rsi,rcx,r8,r9,r10,r11,rbx,r12..r15,ymms.
#   The result is written directly (accumulated fully in registers),
#   so the destination does not need to be pre-zeroed.
# -------------------------------------------------------------------------
    .macro MATMUL M, N, K, DSTP, LP, RP
    mov \M, %rdi                  # remaining row count
    mov \N, %r12                  # N
    mov \K, %r13                  # K
    mov \DSTP, %r14               # dst base (advances per row)
    mov \LP, %r15                 # left-matrix base (advances per row)
    mov \RP, %rbx                 # right-matrix base
    mov %r12, %rsi
    shl $3, %rsi                  # rsi = N*8 : dst row stride (also R row stride)
    mov %r12, %r10
    and $-4, %r10                 # r10 = N & ~3 : count of vector-wide columns
100:
    xor %ecx, %ecx                # j = 0
200:
    cmp %r10, %rcx
    jae 500f
    # --- vector part: dst[i][j..j+3] = sum_k L[i][k] * R[k][j..j+3] ---
    vpxor %ymm0, %ymm0, %ymm0     # accumulator
    mov %r15, %r11                # walk L row scalars
    mov %rbx, %r9                 # walk R rows
    mov %r13, %r8                 # k = K
300:
    vmovsd (%r11), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmulpd (%r9,%rcx,8), %ymm1, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add $8, %r11
    add %rsi, %r9
    sub $1, %r8
    jnz 300b
    vmovupd %ymm0, (%r14,%rcx,8)
    add $4, %rcx
    jmp 200b
500:
    # --- scalar tail for remaining columns (N % 4) ---
    cmp %r12, %rcx
    jae 600f
    vpxor %xmm0, %xmm0, %xmm0     # scalar accumulator
    mov %r15, %r11
    mov %rbx, %r9
    mov %r13, %r8
700:
    vmovsd (%r11), %xmm1
    vmulsd (%r9,%rcx,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $8, %r11
    add %rsi, %r9
    sub $1, %r8
    jnz 700b
    vmovsd %xmm0, (%r14,%rcx,8)
    add $1, %rcx
    jmp 500b
600:
    # --- next row ---
    add %rsi, %r14                # advance dst row pointer by N doubles
    lea (%r15,%r13,8), %r15       # advance L row pointer by K doubles
    sub $1, %rdi
    jnz 100b
    .endm

mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp                 # frame space for spilled values

    # spill register arguments we need later
    mov %rdi, -48(%rbp)           # ni
    mov %rsi, -56(%rbp)           # nj
    mov %rcx, -64(%rbp)           # nl
    mov %r8,  -72(%rbp)           # nm
    mov %r9,  -80(%rbp)           # E

    # stack arguments (relative to rbp):
    #   A = 16(%rbp), B = 24(%rbp), F = 32(%rbp),
    #   C = 40(%rbp), D = 48(%rbp), G = 56(%rbp)

    # E (ni x nj) = A (ni x nk) * B (nk x nj)
    MATMUL %rdi, %rsi, %rdx, %r9, 16(%rbp), 24(%rbp)

    # F (nj x nl) = C (nj x nm) * D (nm x nl)
    MATMUL -56(%rbp), -64(%rbp), -72(%rbp), 32(%rbp), 40(%rbp), 48(%rbp)

    # G (ni x nl) = E (ni x nj) * F (nj x nl)
    MATMUL -48(%rbp), -64(%rbp), -56(%rbp), 56(%rbp), -80(%rbp), 32(%rbp)

    add $64, %rsp
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size mm3, .-mm3
