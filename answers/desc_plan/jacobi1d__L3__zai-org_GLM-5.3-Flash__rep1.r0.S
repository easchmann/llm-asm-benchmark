# jacobi1d(long tsteps, long n, double *A, double *B)
# System V AMD64: rdi=tsteps, rsi=n, rdx=A, rcx=B
# GNU assembler, AT&T syntax. AVX (no AVX-512), no calls.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # ---- load arguments into callee-saved registers ----
    mov     %rdi, %rbx              # rbx = tsteps (down-counter)
    mov     %rdx, %r12              # r12 = A
    mov     %rcx, %r13              # r13 = B

    # ---- precompute loop counts ----
    lea     -2(%rsi), %r14          # r14 = M = n - 2 (interior elements)
    mov     %r14, %r15              # r15 = M
    shr     $2, %r14                # r14 = v = M / 4   (full YMM vectors)
    and     $3, %r15                # r15 = r = M & 3   (scalar remainder)

    # ---- constants: ymm15 / xmm3 = 1/3 ----
    vbroadcastsd third(%rip), %ymm15
    vmovsd      third(%rip), %xmm3

.Ltime_loop:                        # do { ... } while (--tsteps != 0)

    # ================= Pass 1: B[i] = (A[i-1]+A[i]+A[i+1]) * (1/3) =================
    lea     8(%r12), %rax           # rax = p -> &A[1]
    lea     8(%r13), %rdx           # rdx = q -> &B[1]
    mov     %r14, %rcx              # v iterations
    test    %rcx, %rcx
    jz      .Ls1
.Lv1:
    vmovupd -8(%rax), %ymm0         # A[i-1 .. i+2]
    vmovupd  (%rax), %ymm1          # A[i   .. i+3]
    vmovupd  8(%rax), %ymm2         # A[i+1 .. i+4]
    vaddpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm2, %ymm0, %ymm0
    vmulpd   %ymm15, %ymm0, %ymm0
    vmovupd  %ymm0, (%rdx)          # B[i .. i+3]
    add     $32, %rax
    add     $32, %rdx
    dec     %rcx
    jnz     .Lv1
.Ls1:
    mov     %r15, %rcx              # r iterations
    test    %rcx, %rcx
    jz      .Lp2
.Lr1:
    vmovsd  -8(%rax), %xmm0
    vaddsd  (%rax), %xmm0, %xmm0
    vaddsd  8(%rax), %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    add     $8, %rax
    add     $8, %rdx
    dec     %rcx
    jnz     .Lr1

    # ================= Pass 2: A[i] = (B[i-1]+B[i]+B[i+1]) * (1/3) =================
.Lp2:
    lea     8(%r13), %rax           # rax = p -> &B[1]
    lea     8(%r12), %rdx           # rdx = q -> &A[1]
    mov     %r14, %rcx
    test    %rcx, %rcx
    jz      .Ls2
.Lv2:
    vmovupd -8(%rax), %ymm0
    vmovupd  (%rax), %ymm1
    vmovupd  8(%rax), %ymm2
    vaddpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm2, %ymm0, %ymm0
    vmulpd   %ymm15, %ymm0, %ymm0
    vmovupd  %ymm0, (%rdx)
    add     $32, %rax
    add     $32, %rdx
    dec     %rcx
    jnz     .Lv2
.Ls2:
    mov     %r15, %rcx
    test    %rcx, %rcx
    jz      .Lnext
.Lr2:
    vmovsd  -8(%rax), %xmm0
    vaddsd  (%rax), %xmm0, %xmm0
    vaddsd  8(%rax), %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    add     $8, %rax
    add     $8, %rdx
    dec     %rcx
    jnz     .Lr2

.Lnext:
    dec     %rbx
    jnz     .Ltime_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
third:
    .quad 0x3FD5555555555555        # 1/3 as a double
