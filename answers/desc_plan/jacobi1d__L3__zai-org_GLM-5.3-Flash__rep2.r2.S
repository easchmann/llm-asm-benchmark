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
    movq    \src, %rcx
    lea     8(\src), %rsi
    movq    %rdi, %rax
    testq   %rax, %rax
    jz      .Ltail\@
.Lvec\@:
    vmovupd (%rcx), %ymm0                # s[i-1 .. i+2]
    vmovupd 8(%rcx), %ymm1               # s[i   .. i+3]
    vaddpd  %ymm1, %ymm0, %ymm2          # ymm2 = s[i-1..i+2] + s[i..i+3]
    vmovupd 16(%rcx), %ymm1              # s[i+1 .. i+4]
    vaddpd  %ymm1, %ymm2, %ymm2          # ymm2 += s[i+1..i+4]
    vdivpd  %ymm4, %ymm2, %ymm2          # ymm2 /= 3.0 (packed)
    vmovupd %ymm2, (%rsi)
    addq    $32, %rcx
    addq    $32, %rsi
    decq    %rax
    jnz     .Lvec\@
.Ltail\@:
    movq    %rdx, %rax
    testq   %rax, %rax
    jz      .Ldone\@
.Ltl\@:
    vmovsd  (%rcx), %xmm0                # s[i-1]
    vaddsd  8(%rcx), %xmm0, %xmm0        # + s[i]
    vaddsd  16(%rcx), %xmm0, %xmm0       # + s[i+1]
    vdivsd  %xmm4, %xmm0, %xmm0          # / 3.0 (low lane of broadcast ymm4)
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rcx
    addq    $8, %rsi
    decq    %rax
    jnz     .Ltl\@
.Ldone\@:
    .endm

jacobi1d:
    movq    %rdi, %r8               # r8 = tsteps
    movq    %rsi, %r9               # r9 = n
    movq    %rdx, %r10              # r10 = A
    movq    %rcx, %r11              # r11 = B

    leaq    -2(%r9), %rdi           # m = n - 2 (interior length)
    movq    %rdi, %rdx
    andq    $3, %rdx                # rdx = tail = m & 3
    shrq    $2, %rdi                # rdi = vc = m >> 2

    vbroadcastsd .Lthree(%rip), %ymm4  # ymm4 = {3.0,3.0,3.0,3.0}

.Ltstep:
    SWEEP   %r10, %r11              # B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    SWEEP   %r11, %r10              # A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    decq    %r8
    jnz     .Ltstep

    ret
    .size jacobi1d, . - jacobi1d
