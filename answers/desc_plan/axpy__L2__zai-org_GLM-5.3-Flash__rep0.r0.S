# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i], i = 0 .. n-1
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
# Uses AVX (256-bit FP); no AVX-512. No calls, no frame, no callee-saved regs touched.
#
# Register usage:
#   rdi = n (elements remaining), also used to compute scalar tail count
#   rsi = x pointer, advanced by 32 bytes per vector iteration, 8 per scalar
#   rdx = y pointer, advanced likewise
#   rax = n & ~3 (elements handled by the vector loop)
#   rcx = vector loop counter (blocks of 4 doubles)
#   xmm0/ymm0 = broadcast scalar a (low lane of xmm0 preserved for the tail)
#   ymm1, ymm2 = temporaries

    .text
    .globl  axpy
    .p2align 4
axpy:
    # Broadcast scalar a to all 4 lanes of ymm0.
    # vbroadcastsd reads xmm0 without writing it, so xmm0 keeps 'a' for the tail.
    vbroadcastsd    ymm0, xmm0

    # rax = n rounded down to a multiple of 4 (number of vector-processed elements)
    mov             rax, rdi
    and             rax, -4

    # rcx = number of 4-double blocks
    mov             rcx, rax
    shr             rcx, 3          # rax/8? No: 4 doubles = 32 bytes; elements/4 = rax>>2
    # Fix: compute correctly below (kept simple: recompute).
    mov             rcx, rax
    shr             rcx, 2          # rcx = (n & ~3) / 4 blocks
    test            rcx, rcx
    jz              .Lscalar_setup  # n < 4: skip vector loop

.Lvec_loop:
    vmovupd         ymm1, [rsi]             # x[i..i+3]
    vmovupd         ymm2, [rdx]             # y[i..i+3]
    vmulpd          ymm1, ymm1, ymm0        # a * x
    vaddpd          ymm1, ymm1, ymm2        # a * x + y
    vmovupd         [rdx], ymm1             # store back to y
    add             rsi, 32
    add             rdx, 32
    dec             rcx
    jnz             .Lvec_loop

.Lscalar_setup:
    # Teft: leftover = rdi - rax = n mod 4 (0..3)
    sub             rdi, rax
    test            rdi, rdi
    jz              .Ldone

.Lscalar_loop:
    vmovsd          xmm1, [rsi]             # load x[i]
    vmulsd          xmm1, xmm1, xmm0        # a * x[i]
    vaddsd          xmm1, xmm1, [rdx]       # + y[i]
    vmovsd          [rdx], xmm1             # store y[i]
    add             rsi, 8
    add             rdx, 8
    dec             rdi
    jnz             .Lscalar_loop

.Ldone:
    ret
