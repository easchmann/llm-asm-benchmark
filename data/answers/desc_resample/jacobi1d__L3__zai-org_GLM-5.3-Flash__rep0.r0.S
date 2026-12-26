# jacobi1d(long tsteps, long n, double *A, double *B)
#
# Each timestep:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i = 1 .. n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i = 1 .. n-2
# Elements 0 and n-1 of both arrays are left untouched.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX (256-bit) for the main loop, scalar AVX for the tail.

    .section .rodata
    .align 32
third:
    .double 0.3333333333333333      # 1.0/3.0

    .text
    .globl jacobi1d
    .type  jacobi1d, @function

# ---- one smoothing pass: D[i] = (S[i-1] + S[i] + S[i+1]) * (1/3) ----
# \S : source array register, \D : destination array register
# \lbl : unique label suffix
# expects: %rax = m = n-2, %ymm5 = broadcast 1/3
# clobbers: %rcx, %rdx, %ymm0-%ymm2 / %xmm0
.macro DO_PASS S, D, lbl
    mov    %rax, %rcx               # cnt = m >> 2  (number of 4-wide chunks)
    shr    $2, %rcx
    xor    %edx, %edx               # vector element index k (in units of elements)
    test   %rcx, %rcx
    jz     .Ltail\lbl
.Lvec\lbl:
    vmovupd (%\S,%rdx,8), %ymm0    # S[k]
    vmovupd 8(%\S,%rdx,8), %ymm1   # S[k+1]
    vmovupd 16(%\S,%rdx,8), %ymm2  # S[k+2]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, 8(%\D,%rdx,8)   # D[k+1 .. k+4]  (interior elements)
    add    $4, %rdx
    dec    %rcx
    jnz    .Lvec\lbl
.Ltail\lbl:
    cmp    %rax, %rdx               # while k < m
    jge    .Ldone\lbl
.Lsc\lbl:
    vmovsd (%\S,%rdx,8), %xmm0     # S[k]
    vaddsd 8(%\S,%rdx,8), %xmm0, %xmm0   # + S[k+1]
    vaddsd 16(%\S,%rdx,8), %xmm0, %xmm0  # + S[k+2]
    vmulsd %xmm5, %xmm0, %xmm0
    vmovsd %xmm0, 8(%\D,%rdx,8)    # D[k+1]
    inc    %rdx
    cmp    %rax, %rdx
    jl     .Lsc\lbl
.Ldone\lbl:
.endm

jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    push   %r15
    push   %r13
    push   %r12

    mov    %rdi, %r15               # tsteps
    mov    %rsi, %rax
    add    $-2, %rax                # m = n - 2  (number of interior elements)
    mov    %rdx, %r13               # A
    mov    %rcx, %r12               # B
    vbroadcastsd third(%rip), %ymm5

.Ltimestep:
    DO_PASS %r13, %r12, _ab       # B[1..n-2] from A
    DO_PASS %r12, %r13, _ba       # A[1..n-2] from (new) B
    dec    %r15
    jnz    .Ltimestep

    vzeroupper
    pop    %r12
    pop    %r13
    pop    %r15
    ret
    .size jacobi1d, .-jacobi1d
