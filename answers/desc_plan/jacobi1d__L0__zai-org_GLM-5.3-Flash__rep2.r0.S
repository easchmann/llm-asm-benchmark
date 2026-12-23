# jacobi1d - 1D Jacobi stencil, x86-64 System V, GNU AS, AT&T syntax
#
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Per time step: two identical sweeps, first src=A dst=B, then src=B dst=A,
# using src/dst pointer swap, so one body serves both sweeps.

    .text
    .globl jacobi1d

jacobi1d:
    push    %rbx

    # rbx = sweep counter = 2 * tsteps
    lea     (%rdi,%rdi), %rbx

    # r8 = src base (A), r9 = dst base (B)
    mov     %rdx, %r8
    mov     %rcx, %r9

    # q = (n-2) >> 2  -> rdi (constant across all sweeps)
    lea     -2(%rsi), %rdi
    mov     %rdi, %rax
    shr     $2, %rax
    mov     %rax, %rdi

    # rem = (n-2) & 3 -> rsi (constant across all sweeps)
    mov     %rdi, %rax
    shl     $2, %rax
    sub     %rax, %rsi          # rsi = (n-2) - 4*q

    # scalar division constant 3.0: low lane in xmm3, all lanes in ymm3
    vmovsd  3.0(%rip), %xmm3
    vbroadcastsd %xmm3, %ymm3

.Lsweep:
    # run-src pointer = src base (points at src[i-1] for first i=1)
    mov     %r8, %rax
    # run-dst pointer = dst base + 8 (points at dst[i] for first i=1)
    lea     8(%r9), %rdx

    # vector block loop, q iterations
    mov     %rdi, %rcx
    test    %rcx, %rcx
    jz      .Lvec_done
.Lvec:
    vmovupd (%rax), %ymm0          # src[i-1 .. i+2]
    vmovupd 8(%rax), %ymm1         # src[i   .. i+3]
    vmovupd 16(%rax), %ymm2        # src[i+1 .. i+4]
    vaddpd  %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)          # dst[i .. i+3]
    add     $32, %rax
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvec
.Lvec_done:

    # scalar remainder loop, rem iterations (rem may be 0)
    mov     %rsi, %r10
    test    %r10, %r10
    jz      .Lscal_done
.Lscal:
    vmovsd  (%rax), %xmm0          # src[i-1]
    vaddsd  8(%rax), %xmm0, %xmm0  # + src[i]
    vaddsd  16(%rax), %xmm0, %xmm0 # + src[i+1]
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)          # dst[i]
    add     $8, %rax
    add     $8, %rdx
    dec     %r10
    jnz     .Lscal
.Lscal_done:

    # swap src and dst bases, next sweep
    xchg    %r8, %r9
    dec     %rbx
    jnz     .Lsweep

    vzeroupper
    pop     %rbx
    ret
