# jacobi1d - Jacobi 1D stencil, two sweeps per time step.
# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .text
    .globl jacobi1d
    .type  jacobi1d, @function

# SWEEP src, dst : dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0 for i = 1..n-2
# Uses: rcx = source cursor (byte offset 8*(i-1)), rsi = dest cursor (byte offset 8*i),
#       rax = chunk/element counter, rdi = vc, rdx = tail (set up by caller),
#       ymm4 = broadcast 3.0 (set up by caller)
    .macro SWEEP src, dst
    lea     %rcx, [\src]
    lea     %rsi, [\dst + 8]
    mov     %rax, %rdi
    test    %rax, %rax
    jz      .Ltail\@
.Lvec\@:
    vmovupd %ymm0, [%rcx]           # src[i-1 .. i+2]
    vmovupd %ymm1, [%rcx + 8]       # src[i   .. i+3]
    vaddpd  %ymm2, %ymm1, %ymm0
    vmovupd %ymm1, [%rcx + 16]      # src[i+1 .. i+4]
    vaddpd  %ymm2, %ymm2, %ymm1
    vdivpd  %ymm2, %ymm2, %ymm4
    vmovupd [%rsi], %ymm2
    add     %rcx, 32
    add     %rsi, 32
    dec     %rax
    jnz     .Lvec\@
.Ltail\@:
    mov     %rax, %rdx
    test    %rax, %rax
    jz      .Ldone\@
.Ltl\@:
    vmovsd  %xmm0, [%rcx]           # src[i-1]
    vaddsd  %xmm0, %xmm0, [%rcx + 8]        # + src[i]
    vaddsd  %xmm0, %xmm0, [%rcx + 16]       # + src[i+1]
    vdivsd  %xmm0, %xmm0, [rip + .Lthree]   # / 3.0
    vmovsd  [%rsi], %xmm0
    add     %rcx, 8
    add     %rsi, 8
    dec     %rax
    jnz     .Ltl\@
.Ldone\@:
    .endm

jacobi1d:
    mov     %r8,  %rdi              # tsteps
    mov     %r9,  %rsi              # n
    mov     %r10, %rdx              # A
    mov     %r11, %rcx              # B

    lea     %rdi, [%r9 - 2]         # m = n - 2 (interior length)
    mov     %rdx, %rdi
    and     %rdx, 3                 # tail = m & 3
    shr     %rdi, 2                 # vc = m >> 2

    vbroadcastsd %ymm4, [rip + .Lthree]  # ymm4 = {3.0,3.0,3.0,3.0}

.Ltstep:
    SWEEP   %r10, %r11              # B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    SWEEP   %r11, %r10              # A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    dec     %r8
    jnz     .Ltstep

    ret
    .size jacobi1d, . - jacobi1d
