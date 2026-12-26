.globl axpy
.text

# void axpy(long n, double a, const double *x, double *y)
# System V: %rdi = n, %xmm0 = a, %rsi = x, %rdx = y

axpy:
    # Broadcast scalar a to all 4 lanes of ymm5
    vbroadcastsd %xmm0, %ymm5

    # We'll process 4 doubles at a time using AVX2 (YMM)
    movq    %rdi, %rcx
    xorq    %rax, %rax              # i = 0

    # Check if we can do vectorized 4-wide
    cmp $4, %rcx
    jl  .Lscalar_loop

    # Vectorized loop: 4 doubles per iteration
.Lvector_loop:
    vmovupd (%rsi, %rax, 8), %ymm0   # load 4 x-values
    vmulpd  %ymm5, %ymm0, %ymm0      # multiply by a
    vmovupd (%rdx, %rax, 8), %ymm1   # load 4 y-values
    vaddpd  %ymm1, %ymm0, %ymm0      # add
    vmovupd %ymm0, (%rdx, %rax, 8)   # store back

    addq    $4, %rax
    subq    $4, %rcx
    cmp $4, %rcx
    jge .Lvector_loop

.Lscalar_loop:
    testq   %rcx, %rcx
    jz  .Ldone

    # Scalar remainder loop
.Lscalar_loop_body:
    movsd   (%rsi, %rax, 8), %xmm0   # x[i]
    mulsd   %xmm5, %xmm0             # a * x[i]
    addsd   (%rdx, %rax, 8), %xmm0   # + y[i]
    movsd   %xmm0, (%rdx, %rax, 8)   # store back

    incq    %rax
    decq    %rcx
    jnz .Lscalar_loop_body

.Ldone:
    vzeroupper
    ret
