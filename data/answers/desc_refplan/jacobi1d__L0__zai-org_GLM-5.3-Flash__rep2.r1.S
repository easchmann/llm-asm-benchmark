# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# for (long t = 0; t < tsteps; t++) {
#     for (long i = 1; i < n - 1; i++)
#         B[i] = (A[i - 1] + A[i] + A[i + 1]) / 3.0;
#     for (long i = 1; i < n - 1; i++)
#         A[i] = (B[i - 1] + B[i] + B[i + 1]) / 3.0;
# }
#
# System V AMD64: tsteps = %rdi, n = %rsi, A = %rdx, B = %rcx.

    .text
    .globl jacobi1d
    .type  jacobi1d, @function

    .section .rodata
    .align 32
const3:
    .double 3.0

    .text
jacobi1d:
    # Total number of half-steps = 2 * tsteps.
    # Each half-step computes dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    # for 1 <= i <= n-2, then the pointers are swapped, so half-step 0 goes
    # A -> B and half-step 1 goes B -> A, etc. The number of half-steps is
    # even, so after the last half-step A and B hold the correct values.
    add     %rdi, %rdi

    # ymm2 = broadcast of 3.0 (low lane xmm2 = 3.0 is used by the scalar code).
    vbroadcastsd const3(%rip), %ymm2

.Lhalf_step:
    # r8 = 1 + (floor((n-2)/4) * 4): exclusive end of the vector part.
    # The vector part handles i .. i+3 with 1 <= i and i+3 <= n-2, so the
    # highest element read is src[r8], and r8 <= n-1: never out of bounds.
    lea     -2(%rsi), %r8
    and     $-4, %r8
    inc     %r8
    # r9 = n - 1: exclusive end of the whole interior (scalar tail end).
    lea     -1(%rsi), %r9

    # ---- vector part: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0 ----
    mov     $1, %rax
.Lvector:
    cmp     %r8, %rax
    jae     .Lscalar
    vmovupd -8(%rdx, %rax, 8), %ymm0        # src[i-1 .. i+2]
    vmovupd (%rdx, %rax, 8), %ymm1          # src[i   .. i+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rdx, %rax, 8), %ymm1         # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0             # matches scalar: real division
    vmovupd %ymm0, (%rcx, %rax, 8)
    add     $4, %rax
    jmp     .Lvector

    # ---- scalar tail: same operations on single doubles ----
.Lscalar:
    cmp     %r9, %rax
    jae     .Lend_half
    vmovsd  -8(%rdx, %rax, 8), %xmm0        # src[i-1]
    vaddsd  (%rdx, %rax, 8), %xmm0, %xmm0   # + src[i]
    vaddsd  8(%rdx, %rax, 8), %xmm0, %xmm0  # + src[i+1]
    vdivsd  %xmm2, %xmm0, %xmm0             # / 3.0
    vmovsd  %xmm0, (%rcx, %rax, 8)
    inc     %rax
    jmp     .Lscalar

.Lend_half:
    # Swap source and destination for the next half-step.
    mov     %rdx, %r10
    mov     %rcx, %rdx
    mov     %r10, %rcx
    dec     %rdi
    jnz     .Lhalf_step

    vzeroupper
    ret

    .size jacobi1d, . - jacobi1d

# Notes:
# - n = 3: interior is only element 1; r8 = 1 so the vector loop never runs and
#   the scalar loop handles i = 1. Boundary elements 0 and n-1 are never written
#   in either array.
# - tsteps >= 1 guarantees at least two half-steps are executed.
# - Only caller-saved registers are used.
