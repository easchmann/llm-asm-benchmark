# heat3d: 3D heat equation stencil, two coupled passes per time step.
# GNU assembler, AT&T syntax, x86-64 System V Linux.
# Uses AVX (256-bit) for the k-direction inner loops, with a scalar tail.

    .text
    .globl heat3d
    .type  heat3d,@function

# 0.125 constant (4 lanes) for vmulpd / vmulsd
    .section .rodata
    .align 32
V125:
    .double 0.125, 0.125, 0.125, 0.125

    .text

# ---------------------------------------------------------------------------
# Macro: one full pass over the array.
#   \src : register holding source array pointer
#   \dst : register holding destination array pointer
# For every interior (i,j,k):  dst = src[c] + 0.125*(src[i+1]-2c+src[i-1])
#                                      + 0.125*(src[j+1]-2c+src[j-1])
#                                      + 0.125*(src[k+1]-2c+src[k-1])
# Register state expected on entry:
#   %r14 = n, %rsp points to: (%rsp)=kvec_bytes, 8(%rsp)=n*8, 16(%rsp)=n*n*8
# Volatile inside: rax,rdx,rcx,rsi,rdi,r8-r11 + ymm0-ymm8,ymm15
# Preserved: %rbp (i), %rbx (j), %r12-%r15
# ---------------------------------------------------------------------------
    .macro STENCIL src, dst
    movq    8(%rsp), %rsi          # nB  = n*8   (byte stride of j)
    movq    16(%rsp), %rdi         # nnB = n*n*8 (byte stride of i)
    movq    $1, %rbp               # i = 1
.Li\@:
    movq    $1, %rbx               # j = 1
.Lj\@:
    # byte offset of element (i,j,k=0) = (i*nn + j*n)*8
    movq    %rbp, %rax
    imulq   %rdi, %rax             # i * nnB
    movq    %rbx, %rcx
    imulq   %rsi, %rcx             # j * nB
    addq    %rcx, %rax
    leaq    8(\dst,%rax,1), %rdx   # q   = dst + off + 8   (k=1)
    leaq    8(\src,%rax,1), %rax   # p   = src + off + 8   (k=1)
    leaq    (%rax,%rsi,1), %r8     # p + nB   (j+1)
    movq    %rax, %r9
    subq    %rsi, %r9              # p - nB   (j-1)
    leaq    (%rax,%rdi,1), %r10    # p + nnB  (i+1)
    movq    %rax, %r11
    subq    %rdi, %r11             # p - nnB  (i-1)
    movq    (%rsp), %rcx           # kvec_bytes = ((n-2) & ~3)*8
    leaq    (%rax,%rcx,1), %rcx    # vlim = p + kvec_bytes
    cmpq    %rcx, %rax             # if p >= vlim there is no full vector:
    jae     .Ltailstart\@          # skip the vector loop entirely
.Lvec\@:
    vmovupd (%rax), %ymm0          # c
    vmovupd 8(%rax), %ymm5         # A[k+1]
    vmovupd -8(%rax), %ymm6        # A[k-1]
    vmovupd (%r8), %ymm3           # A[j+1]
    vmovupd (%r9), %ymm4           # A[j-1]
    vmovupd (%r10), %ymm1          # A[i+1]
    vmovupd (%r11), %ymm2          # A[i-1]
    vaddpd  %ymm0, %ymm0, %ymm15   # 2c
    vsubpd  %ymm15, %ymm1, %ymm7   # A[i+1] - 2c
    vaddpd  %ymm2, %ymm7, %ymm8    # + A[i-1]        (t1)
    vmulpd  V125(%rip), %ymm8, %ymm8   # 0.125 * t1
    vaddpd  %ymm0, %ymm8, %ymm8    # c + 0.125*t1
    vsubpd  %ymm15, %ymm3, %ymm7   # A[j+1] - 2c
    vaddpd  %ymm4, %ymm7, %ymm7    # + A[j-1]        (t2)
    vmulpd  V125(%rip), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm8, %ymm8    # + 0.125*t2
    vsubpd  %ymm15, %ymm5, %ymm7   # A[k+1] - 2c
    vaddpd  %ymm6, %ymm7, %ymm7    # + A[k-1]        (t3)
    vmulpd  V125(%rip), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm8, %ymm8    # + 0.125*t3
    vmovupd %ymm8, (%rdx)
    addq    $32, %rax
    addq    $32, %rdx
    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %r10
    addq    $32, %r11
    cmpq    %rcx, %rax
    jb      .Lvec\@
.Ltailstart\@:
    # scalar tail: remaining (n-2) & 3 points
    leaq    -2(%r14), %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Ltailend\@
.Ltail\@:
    vmovsd  (%rax), %xmm0
    vmovsd  8(%rax), %xmm5
    vmovsd  -8(%rax), %xmm6
    vmovsd  (%r8), %xmm3
    vmovsd  (%r9), %xmm4
    vmovsd  (%r10), %xmm1
    vmovsd  (%r11), %xmm2
    vaddsd  %xmm0, %xmm0, %xmm15
    vsubsd  %xmm15, %xmm1, %xmm7
    vaddsd  %xmm2, %xmm7, %xmm8
    vmulsd  V125(%rip), %xmm8, %xmm8
    vaddsd  %xmm0, %xmm8, %xmm8
    vsubsd  %xmm15, %xmm3, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7
    vmulsd  V125(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm8, %xmm8
    vsubsd  %xmm15, %xmm5, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    vmulsd  V125(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm8, %xmm8
    vmovsd  %xmm8, (%rdx)
    addq    $8, %rax
    addq    $8, %rdx
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10
    addq    $8, %r11
    decq    %rcx
    jnz     .Ltail\@
.Ltailend\@:
    incq    %rbx
    leaq    -1(%r14), %rax
    cmpq    %rax, %rbx
    jb      .Lj\@
    incq    %rbp
    leaq    -1(%r14), %rax
    cmpq    %rax, %rbp
    jb      .Li\@
    .endm

# ---------------------------------------------------------------------------
# void heat3d(long tsteps, long n, double *A, double *B)
#   %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
# ---------------------------------------------------------------------------
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp              # spill area: constants derived from n

    movq    %rdi, %r15             # tsteps
    movq    %rsi, %r14             # n
    movq    %rdx, %r12             # A
    movq    %rcx, %r13             # B

    movq    %rsi, %rax
    shlq    $3, %rax
    movq    %rax, 8(%rsp)          # n * 8
    imulq   %rsi, %rax
    movq    %rax, 16(%rsp)         # n * n * 8
    leaq    -2(%rsi), %rax         # m = n-2 interior points along k
    andq    $-4, %rax
    shlq    $3, %rax
    movq    %rax, (%rsp)           # kvec_bytes = (m & ~3) * 8

    testq   %r15, %r15
    jz      .Ldone
.Ltime:
    STENCIL %r12, %r13             # B <- stencil(A)
    STENCIL %r13, %r12             # A <- stencil(B)
    decq    %r15
    jnz     .Ltime
.Ldone:
    vzeroupper
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
