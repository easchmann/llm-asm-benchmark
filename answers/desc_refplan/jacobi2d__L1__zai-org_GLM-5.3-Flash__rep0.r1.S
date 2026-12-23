    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

    .section .rodata
    .align 32
.Lcst:
    .double 0.2, 0.2, 0.2, 0.2

    .text
jacobi2d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    push    %rbx
    push    %r12

    add     %rdi, %rdi              # rdi = 2 * tsteps (half-steps)
    vbroadcastsd .Lcst(%rip), %ymm15

.Louter:
    # rbx = src row i-1, r10 = src row i, r12 = src row i+1, r11 = dst row i
    mov     %rdx, %rbx
    lea     (%rdx,%rsi,8), %r10
    lea     (%r10,%rsi,8), %r12
    lea     (%rcx,%rsi,8), %r11
    mov     $1, %r8                 # i = 1

.Lrowloop:
    # rax = 1 + ((n-2) & -4)  : end of the vector part
    # (must be recomputed here: rax is clobbered by the scalar part / next-row code)
    lea     -2(%rsi), %rax
    and     $-4, %rax
    inc     %rax

    mov     $1, %r9                 # j = 1

    # vector part: while j < rax
.Lvecloop:
    cmp     %rax, %r9
    jae     .Lscalar
    vmovupd (%r10,%r9,8), %ymm0
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0
    vaddpd  8(%r10,%r9,8), %ymm0, %ymm0
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)
    add     $4, %r9
    jmp     .Lvecloop

    # scalar part: while j < n-1
.Lscalar:
    lea     -1(%rsi), %rax
    cmp     %rax, %r9
    jae     .Lnextrow
    vmovsd  (%r10,%r9,8), %xmm0
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r9,8)
    inc     %r9
    jmp     .Lscalar

.Lnextrow:
    # advance the four row pointers by 8*n bytes
    lea     (%rbx,%rsi,8), %rbx
    lea     (%r10,%rsi,8), %r10
    lea     (%r12,%rsi,8), %r12
    lea     (%r11,%rsi,8), %r11
    inc     %r8
    lea     -1(%rsi), %rax          # rax = n - 1
    cmp     %rax, %r8
    jb      .Lrowloop

    # swap source and destination for the next half-step
    xchg    %rdx, %rcx
    dec     %rdi
    jnz     .Louter

    pop     %r12
    pop     %rbx
    vzeroupper
    ret

    .size   jacobi2d, .-jacobi2d
