# jacobi2d - 5-point Jacobi stencil, SSE2/AVX2 allowed, no AVX-512
# void jacobi2d(long tsteps, long n, double *A, double *B)

    .text
    .globl  jacobi2d
    .p2align 4
jacobi2d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    add     %rdi, %rdi              # 2*tsteps half-steps (swap src/dst each)
    mov     %rsi, %rbp
    shl     $3, %rbp                # rbp = 8*n (row stride in bytes)
    mov     %rsi, %r13
    dec     %r13                    # r13 = n - 1 (last valid index)
    vbroadcastsd .Lc02(%rip), %ymm15   # ymm15 = 0.2 broadcast

.Lstep:
    # row pointers for i = 1:
    lea     (%rdx,%rbp), %r10       # r10 = src row i
    mov     %rdx, %rbx              # rbx = src row i-1
    lea     (%rdx,%rbp,2), %r12     # r12 = src row i+1
    lea     (%rcx,%rbp), %r11       # r11 = dst row i

    # rax = 1 + ((n-2) & ~3): end of the 4-wide vector part
    mov     %rsi, %rax
    sub     $2, %rax
    and     $-4, %rax
    add     $1, %rax

    mov     $1, %r8                 # r8 = i

.Lrow:
    mov     $1, %r9                 # r9 = j
    jmp     .Lvcheck

.Lvec:
    vmovupd (%r10,%r9,8), %ymm0                 # centre
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm1        # + left
    vaddpd  8(%r10,%r9,8), %ymm1, %ymm2         # + right
    vaddpd  (%r12,%r9,8), %ymm2, %ymm1          # + row i+1
    vaddpd  (%rbx,%r9,8), %ymm1, %ymm0          # + row i-1
    vmulpd  %ymm15, %ymm0, %ymm0                # * 0.2
    vmovupd %ymm0, (%r11,%r9,8)
    add     $4, %r9
.Lvcheck:
    cmp     %rax, %r9
    jb      .Lvec

.Lsc:
    cmp     %r13, %r9               # while j < n-1
    je      .Lrowend
    vmovsd  (%r10,%r9,8), %xmm0                 # centre
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm1        # + left
    vaddsd  8(%r10,%r9,8), %xmm1, %xmm2         # + right
    vaddsd  (%r12,%r9,8), %xmm2, %xmm1          # + row i+1
    vaddsd  (%rbx,%r9,8), %xmm1, %xmm0          # + row i-1
    vmulsd  %xmm15, %xmm0, %xmm0                # * 0.2
    vmovsd  %xmm0, (%r11,%r9,8)
    inc     %r9
    jmp     .Lsc

.Lrowend:
    add     %rbp, %r10
    add     %rbp, %rbx
    add     %rbp, %r12
    add     %rbp, %r11
    inc     %r8
    cmp     %r13, %r8               # while i < n-1
    jb      .Lrow

    # swap source and destination for the next half-step
    xchg    %rdx, %rcx
    dec     %rdi
    jnz     .Lstep

    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret

    .section .rodata
    .align 8
.Lc02:  .double 0.2
