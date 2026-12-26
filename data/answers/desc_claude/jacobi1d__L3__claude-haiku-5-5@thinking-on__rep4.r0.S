# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V AMD64 arguments:
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each time step runs two sweeps: B <- avg3(A), then A <- avg3(B).
# avg3(x)[i] = (x[i-1] + x[i] + x[i+1]) / 3.0, summed left to right.
# Each sweep is vectorized 4 doubles at a time with AVX, then finished
# with a scalar loop. Only indices 1..n-2 are written.

    .text
    .globl jacobi1d
    .type  jacobi1d, @function

jacobi1d:
    test    %rdi, %rdi
    jle     .Ldone

    mov     %rdx, %r10              # r10 = src (initially A)
    mov     %rcx, %r11              # r11 = dst (initially B)
    mov     %rdi, %r8               # r8  = time steps remaining
    lea     -2(%rsi), %r9           # r9  = n-2 (last interior index)
    lea     -5(%rsi), %rdx          # rdx = n-5 (last start index for a 4-wide block)
    vbroadcastsd .LC3(%rip), %ymm7  # ymm7 = {3.0, 3.0, 3.0, 3.0}

.Ltime:
    mov     $2, %edi                # two sweeps per time step
.Lsweep:
    mov     $1, %eax                # i = 1

    # ---- vector loop: i .. i+3, valid while i <= n-5 ----
.Lvec:
    cmp     %rdx, %rax
    jg      .Lscal
    vmovupd -8(%r10,%rax,8), %ymm0  # src[i-1 .. i+2]
    vmovupd   (%r10,%rax,8), %ymm1  # src[i   .. i+3]
    vmovupd  8(%r10,%rax,8), %ymm2  # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0     # src[i-1] + src[i]
    vaddpd  %ymm2, %ymm0, %ymm0     # (... ) + src[i+1]
    vdivpd  %ymm7, %ymm0, %ymm0     # / 3.0
    vmovupd %ymm0, (%r11,%rax,8)    # dst[i .. i+3]
    add     $4, %rax
    jmp     .Lvec

    # ---- scalar tail: i .. n-2 ----
.Lscal:
    cmp     %r9, %rax
    jg      .Lswap
    vmovsd  -8(%r10,%rax,8), %xmm0
    vaddsd    (%r10,%rax,8), %xmm0, %xmm0
    vaddsd   8(%r10,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    inc     %rax
    jmp     .Lscal

.Lswap:
    xchg    %r10, %r11              # next sweep reads what was just written
    dec     %edi
    jnz     .Lsweep

    dec     %r8
    jnz     .Ltime

    vzeroupper
.Ldone:
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
    .balign 8
.LC3:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
