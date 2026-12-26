# void heat3d(long tsteps, long n, double *A, double *B)
# Swirl update: B <- stencil(A), then A <- stencil(B), repeated tsteps times.
# GNU assembler, AT&T syntax, x86-64 System V. Uses AVX (no AVX-512).

    .text
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # r15 = 8*n*n : bytes per i-plane
    mov     %rsi, %r15
    imul    %rsi, %r15
    sal     $3, %r15

    # ymm15 = 0.125 broadcast
    vmovapd .LC0(%rip), %ymm15

    # rdi = 2*tsteps half-steps; rdx = source, rcx = destination (swapped each half-step)
    add     %rdi, %rdi

.Lhalf_loop:
    mov     $1, %r8                     # i = 1
.Li_loop:
    mov     $1, %r9                     # j = 1
.Lj_loop:
    # ---- compute the six line pointers for source rdx / destination rcx ----
    mov     %r8, %rax
    imul    %r15, %rax                  # i * 8n^2
    mov     %r9, %r10
    imul    %rsi, %r10
    sal     $3, %r10                    # j * 8n
    add     %r10, %rax                  # byte offset of line (i,j)
    mov     %rax, %r14
    add     %rdx, %rax                  # rax = source line (i,j,0)
    add     %rcx, %r14                  # r14 = destination line (i,j,0)

    mov     %rax, %rbx
    sub     %r15, %rbx                  # rbx = source line (i-1,j,0)
    mov     %rax, %rbp
    add     %r15, %rbp                  # rbp = source line (i+1,j,0)

    mov     %rsi, %r12
    sal     $3, %r12                    # 8*n
    mov     %r12, %r13
    neg     %r12
    add     %rax, %r12                  # r12 = source line (i,j-1,0)
    add     %rax, %r13                  # r13 = source line (i,j+1,0)

    # ---- vector part limit: r11 = 1 + ((n-2) & -4) ----
    lea     -2(%rsi), %r11
    and     $-4, %r11
    add     $1, %r11

    mov     $1, %r10                    # k = 1
    jmp     .Lktest

.Lkvec:
    # c = src[k..k+3], 2c in ymm5
    vmovupd (%rax,%r10,8), %ymm0
    vaddpd  %ymm0, %ymm0, %ymm5
    # 0.125 * (A[i+1] - 2c + A[i-1])
    vmovupd (%rbp,%r10,8), %ymm1
    vsubpd  %ymm5, %ymm1, %ymm1
    vaddpd  (%rbx,%r10,8), %ymm1, %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1
    # 0.125 * (A[j+1] - 2c + A[j-1])
    vmovupd (%r13,%r10,8), %ymm2
    vsubpd  %ymm5, %ymm2, %ymm2
    vaddpd  (%r12,%r10,8), %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    # 0.125 * (A[k+1] - 2c + A[k-1])
    vmovupd 8(%rax,%r10,8), %ymm3
    vsubpd  %ymm5, %ymm3, %ymm3
    vaddpd  -8(%rax,%r10,8), %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    # c + sum, store to destination
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%r10,8)
    add     $4, %r10
.Lktest:
    cmp     %r11, %r10
    jb      .Lkvec

    # ---- scalar remainder: k in [r11, n-2] ----
    lea     -1(%rsi), %r11              # limit = n-1
.Lkscal:
    cmp     %r11, %r10
    jae     .Lkdone

    vmovsd  (%rax,%r10,8), %xmm0        # c
    vaddsd  %xmm0, %xmm0, %xmm5         # 2c
    vmovsd  (%rbp,%r10,8), %xmm1        # A[i+1]
    vsubsd  %xmm5, %xmm1, %xmm1
    vaddsd  (%rbx,%r10,8), %xmm1, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1        # 0.125 * d_i
    vmovsd  (%r13,%r10,8), %xmm2        # A[j+1]
    vsubsd  %xmm5, %xmm2, %xmm2
    vaddsd  (%r12,%r10,8), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2        # 0.125 * d_j
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  8(%rax,%r10,8), %xmm3       # A[k+1]
    vsubsd  %xmm5, %xmm3, %xmm3
    vaddsd  -8(%rax,%r10,8), %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3        # 0.125 * d_k
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1         # + c
    vmovsd  %xmm1, (%r14,%r10,8)

    inc     %r10
    jmp     .Lkscal

.Lkdone:
    inc     %r9
    lea     -1(%rsi), %rax
    cmp     %rax, %r9
    jb      .Lj_loop                    # j < n-1
    inc     %r8
    cmp     %rax, %r8
    jb      .Li_loop                    # i < n-1

    # swap source and destination for the next half-step
    xchg    %rdx, %rcx
    dec     %rdi
    jnz     .Lhalf_loop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret

    .section .rodata
    .align 32
.LC0:
    .double 0.125, 0.125, 0.125, 0.125
