# jacobi2d - 5-point Jacobi stencil, two half-steps per time step.
# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    lea     (%rdi,%rdi), %rdi          # rdi = 2 * tsteps half-steps
    lea     -2(%rsi), %r13             # r13 = n - 2 (last interior index)
    lea     -1(%rsi), %r14             # r14 = n - 1 (loop bound)
    vbroadcastsd .Lc02(%rip), %ymm15   # ymm15 = 0.2 in all lanes

.Lhalf:
    # rdx = source, rcx = destination for this half-step
    lea     (%rdx,%rsi,8), %r10        # r10 = source row i   (starts at row 1)
    mov     %rdx, %rbx                 # rbx = source row i-1 (starts at row 0)
    lea     (%r10,%rsi,8), %r12        # r12 = source row i+1 (starts at row 2)
    lea     (%rcx,%rsi,8), %r11        # r11 = destination row i (starts at row 1)
    mov     $1, %r8d                   # r8 = row index i = 1

.Lrow:
    # vector end = 1 + ((n - 2) & ~3): columns handled by the vector part
    mov     %r13, %rax
    and     $-4, %rax
    inc     %rax
    mov     $1, %r9d                   # r9 = column index j = 1
    cmp     %rax, %r9
    jae     .Lscalar

.Lvec:
    # sum = centre + left + right + (i+1) + (i-1), then * 0.2
    vmovupd (%r10,%r9,8), %ymm0        # centre, columns j..j+3
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0   # + left
    vaddpd  8(%r10,%r9,8), %ymm0, %ymm0    # + right
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0     # + row i+1
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0     # + row i-1
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)
    add     $4, %r9
    cmp     %rax, %r9
    jb      .Lvec

.Lscalar:
    cmp     %r14, %r9
    jae     .Lnextrow

.Lscloop:
    # same formula, same order, one element at a time
    vmovsd  (%r10,%r9,8), %xmm0        # centre
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0   # + left
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0    # + right
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0     # + (i+1,j)
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0     # + (i-1,j)
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r9,8)
    inc     %r9
    cmp     %r14, %r9
    jb      .Lscloop

.Lnextrow:
    # advance all four row pointers by 8*n bytes
    lea     (%rbx,%rsi,8), %rbx
    lea     (%r10,%rsi,8), %r10
    lea     (%r12,%rsi,8), %r12
    lea     (%r11,%rsi,8), %r11
    inc     %r8
    cmp     %r14, %r8                  # i < n - 1 ?
    jb      .Lrow

    # swap source and destination for the next half-step
    mov     %rdx, %rax
    mov     %rcx, %rdx
    mov     %rax, %rcx
    dec     %rdi
    jnz     .Lhalf

    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.Lc02:
    .double 0.2
