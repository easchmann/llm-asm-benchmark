# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i], i = 0 .. n-1
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
# Uses AVX (256-bit FP); no AVX-512. No calls, no frame, no callee-saved regs touched.
#
# Register usage:
#   rdi = n (elements remaining for the scalar tail)
#   rsi = x pointer, advanced 32 bytes per vector iteration, 8 per scalar
#   rdx = y pointer, advanced likewise
#   rax = n & ~3 (number of elements handled by the vector loop)
#   rcx = vector loop counter (blocks of 4 doubles)
#   xmm0/ymm0 = broadcast scalar a (low lane of xmm0 preserved for the tail)
#   ymm1, ymm2 = temporaries

    .text
    .globl  axpy
    .p2align 4
axpy:
    # Broadcast scalar a to all 4 lanes of ymm0.
    # vbroadcastsd reads xmm0 without clobbering it, so xmm0 keeps 'a' for the tail.
    vbroadcastsd    %xmm0, %ymm0

    # rax = n rounded down to a multiple of 4 (vector-processed element count)
    mov             %rdi, %rax
    and             $-4, %rax

    # rcx = number of 4-double blocks
    mov             %rax, %rcx
    shr             $2, %rcx
    test            %rcx, %rcx
    jz              .Lscalar_setup          # n < 4: skip vector loop

.Lvec_loop:
    vmovupd         (%rsi), %ymm1           # x[i..i+3]
    vmovupd         (%rdx), %ymm2           # y[i..i+3]
    vmulpd          %ymm0, %ymm1, %ymm1     # a * x
    vaddpd          %ymm2, %ymm1, %ymm1     # a * x + y
    vmovupd         %ymm1, (%rdx)           # store back to y
    add             $32, %rsi
    add             $32, %rdx
    dec             %rcx
    jnz             .Lvec_loop

.Lscalar_setup:
    # Leftover = rdi - rax = n mod 4 (0..3); rsi/rdx already point at element n & ~3
    sub             %rax, %rdi
    test            %rdi, %rdi
    jz              .Ldone

.Lscalar_loop:
    vmovsd          (%rsi), %xmm1           # load x[i]
    vmulsd          %xmm0, %xmm1, %xmm1     # a * x[i]
    vaddsd          (%rdx), %xmm1, %xmm1    # + y[i]
    vmovsd          %xmm1, (%rdx)           # store y[i]
    add             $8, %rsi
    add             $8, %rdx
    dec             %rdi
    jnz             .Lscalar_loop

.Ldone:
    ret
