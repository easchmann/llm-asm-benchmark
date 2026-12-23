# void trmv(long n, const double *L, const double *x, double *y)
# y[i] = sum_{j=0..i} L[i*n + j] * x[j], lower-triangular row-major L.
# GNU assembler, AT&T syntax, System V x86-64. AVX only (no AVX-512, no FMA).

    .text
    .globl trmv
    .type trmv, @function
trmv:
    push   %rbx
    push   %r12

    # rdi = n, rsi = L, rdx = x, rcx = y
    mov    %rdx, %r9                 # r9 = x base (saved across rows)
    mov    %rdi, %r10
    shl    $3, %r10                  # r10 = 8*n (row stride in bytes)
    lea    (%rcx,%r10), %r11         # r11 = y + 8*n (one past y end)
    xor    %r12, %r12                # r12 = i (row index)

.Louter:
    lea    1(%r12), %rbx             # rbx = row length (i+1)
    mov    %rsi, %r8                 # r8 = &L[i*n + 0]
    mov    %r9, %rdx                 # rdx = &x[0]
    vxorpd %ymm0, %ymm0, %ymm0       # accumulator A0
    vxorpd %ymm1, %ymm1, %ymm1       # accumulator A1 (2x unroll)

    # Vector main loop: 8 doubles per iteration (two 4-wide blocks)
    cmp    $8, %rbx
    jl     .Ltail
.Lvec:
    vmovupd   (%r8),  %ymm2
    vmovupd   (%rdx), %ymm3
    vmulpd    %ymm3, %ymm2, %ymm2
    vaddpd    %ymm2, %ymm0, %ymm0

    vmovupd   32(%r8),  %ymm2
    vmovupd   32(%rdx), %ymm3
    vmulpd    %ymm3, %ymm2, %ymm2
    vaddpd    %ymm2, %ymm1, %ymm1

    add    $64, %r8
    add    $64, %rdx
    sub    $8, %rbx
    cmp    $8, %rbx
    jge    .Lvec

.Ltail:
    # Scalar tail: remaining 0..7 elements
    test   %rbx, %rbx
    jz     .Lreduce
.Lsc:
    vmovsd (%r8), %xmm2
    vmulsd (%rdx), %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    add    $8, %r8
    add    $8, %rdx
    dec    %rbx
    jnz    .Lsc

.Lreduce:
    # Horizontal sum of A0 + A1 into a scalar
    vaddpd       %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0
    vmovsd       %xmm0, (%rcx)

    # Advance outer state
    add    $8, %rcx
    add    %r10, %rsi
    inc    %r12
    cmp    %r11, %rcx
    jne    .Louter

    vzeroupper
    pop    %r12
    pop    %rbx
    ret
    .size trmv, .-trmv
