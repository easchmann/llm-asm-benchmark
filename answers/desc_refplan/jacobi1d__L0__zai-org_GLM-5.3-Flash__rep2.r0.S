# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# for (long t = 0; t < tsteps; t++) {
#     for (long i = 1; i < n - 1; i++)
#         B[i] = (A[i - 1] + A[i] + A[i + 1]) / 3.0;
#     for (long i = 1; i < n - 1; i++)
#         A[i] = (B[i - 1] + B[i] + B[i + 1]) / 3.0;
# }
#
# System V AMD64: tsteps = rdi, n = rsi, A = rdx, B = rcx.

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
    # Odd half-step copies src -> dst, then the two pointers are swapped,
    # so half-step 0 goes A -> B, half-step 1 goes B -> A, etc. Since the
    # number of half-steps is even, A and B end as the actual output of the
    # full forward-swap sweep.
    add     rdi, rdi

    # ymm2 = broadcast of 3.0 (low lane xmm2 = 3.0 for scalar code).
    vbroadcastsd ymm2, const3(%rip)

.Lhalf_step:
    # r8 = 1 + (floor((n-2)/4) * 4): exclusive end of the vector part.
    # The vector part handles i .. i+3 with 1 <= i and i+3 <= n-2, so it
    # reads at most src[i+1 .. i+4] with i <= r8-4, i.e. at most index r8
    # which is <= n-1: never out of bounds.
    lea     r8, [rsi - 2]
    and     r8, -4
    inc     r8
    # r9 = n - 1: exclusive end of the whole interior (scalar tail end).
    lea     r9, [rsi - 1]

    # ---- vector part: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0 ----
    mov     rax, 1
.Lvector:
    cmp     rax, r8
    jae     .Lscalar
    vmovupd ymm0, [rdx + 8*rax - 8]     # src[i-1 .. i+2]
    vmovupd ymm1, [rdx + 8*rax]         # src[i   .. i+3]
    vaddpd  ymm0, ymm0, ymm1
    vmovupd ymm1, [rdx + 8*rax + 8]     # src[i+1 .. i+4]
    vaddpd  ymm0, ymm0, ymm1
    vdivpd  ymm0, ymm0, ymm2            # matches scalar: real division
    vmovupd [rcx + 8*rax], ymm0
    add     rax, 4
    jmp     .Lvector

    # ---- scalar tail: same operations on single doubles ----
.Lscalar:
    cmp     rax, r9
    jae     .Lend_half
    vmovsd  xmm0, [rdx + 8*rax - 8]     # src[i-1]
    vaddsd  xmm0, xmm0, [rdx + 8*rax]   # + src[i]
    vaddsd  xmm0, xmm0, [rdx + 8*rax + 8]   # + src[i+1]
    vdivsd  xmm0, xmm0, xmm2            # / 3.0
    vmovsd  [rcx + 8*rax], xmm0
    inc     rax
    jmp     .Lscalar

.Lend_half:
    # Swap source and destination for the next half-step.
    mov     r10, rdx
    mov     rdx, rcx
    mov     rcx, r10
    dec     rdi
    jnz     .Lhalf_step

    vzeroupper
    ret

    .size jacobi1d, . - jacobi1d

# Notes:
# - n = 3: interior is only element 1; r8 = 1 so the vector loop never runs and
#   the scalar loop handles i = 1. Boundary elements 0 and n-1 are never written.
# - tsteps >= 1 guarantees at least two half-steps executed.
# - Only caller-saved registers are used; both A and B are updated in place,
#   exactly as in the C loop nest.
