# jacobi1d - 1D Jacobi stencil, x86-64 System V, GNU AS, AT&T syntax
#
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Per time step: two identical sweeps, first src=A dst=B, then src=B dst=A.
# One sweep body serves both, with src/dst base pointers swapped after each
# sweep. Boundary elements 0 and n-1 are never written, so they keep their
# initial values in both arrays, as required.

    .text
    .globl jacobi1d

jacobi1d:
    push    %rbx

    # rbx = sweep counter = 2 * tsteps
    lea     (%rdi,%rdi), %rbx

    # r8 = src base (A), r9 = dst base (B)
    mov     %rdx, %r8
    mov     %rcx, %r9

    # q = (n-2) >> 2 -> rdi, rem = (n-2) & 3 -> rsi (constant across sweeps)
    lea     -2(%rsi), %rdx          # rdx = n-2
    mov     %rdx, %rax
    shr     $2, %rax                # q
    mov     %rax, %rdi              # rdi = q
    shl     $2, %rax                # 4*q
    sub     %rax, %rdx              # rem = (n-2) - 4*q
    mov     %rdx, %rsi              # rsi = rem

    # scalar division constant 3.0: low lane in xmm3, all lanes in ymm3
    vmovsd  .Lthree(%rip), %xmm3
    vbroadcastsd %xmm3, %ymm3

.Lsweep:
    # run-src pointer = src base (points at src[i-1] for the first i = 1)
    mov     %r8, %rax
    # run-dst pointer = dst base + 8 (points at dst[i] for the first i = 1)
    lea     8(%r9), %rdx

    # vector block loop, q iterations (4 dst elements per iteration)
    mov     %rdi, %rcx
    test    %rcx, %rcx
    jz      .Lvec_done
.Lvec:
    vmovupd (%rax), %ymm0           # src[i-1 .. i+2]
    vmovupd 8(%rax), %ymm1          # src[i   .. i+3]
    vmovupd 16(%rax), %ymm2         # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0     # (src[i-1] + src[i])
    vaddpd  %ymm2, %ymm0, %ymm0     # + src[i+1]
    vdivpd  %ymm3, %ymm0, %ymm0     # / 3.0
    vmovupd %ymm0, (%rdx)           # dst[i .. i+3]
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
    vmovsd  (%rax), %xmm0           # src[i-1]
    vaddsd  8(%rax), %xmm0, %xmm0   # + src[i]
    vaddsd  16(%rax), %xmm0, %xmm0  # + src[i+1]
    vdivsd  %xmm3, %xmm0, %xmm0     # / 3.0
    vmovsd  %xmm0, (%rdx)           # dst[i]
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

    .section .rodata
    .align 8
.Lthree:
    .double 3.0
    .text
