    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each time step is two identical 5-point stencil passes (A->B then B->A),
# so we run 2*tsteps passes, swapping src/dst pointers after each pass.
# Interior only: 1 <= i,j <= n-2.  Borders are never written.
jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    lea     (%rdi,%rdi), %rbx       # rbx = 2*tsteps (pass counter)
    lea     (,%rsi,8), %r12         # r12 = row stride in bytes (n*8)
    lea     -2(%rsi), %r13          # r13 = n-2 = interior count per row
    mov     %r13, %r14
    and     $-4, %r14               # r14 = multiple-of-4 portion for AVX
    vbroadcastsd .LC0(%rip), %ymm7  # ymm7 = {0.2, 0.2, 0.2, 0.2}

    mov     %rdx, %r8               # r8 = src (initially A)
    mov     %rcx, %r9               # r9 = dst (initially B)

    test    %rbx, %rbx
    jz      .Ldone

.Lpass:
    lea     (%r8,%r12), %rdx        # rdx = &src[1][0]
    lea     (%r9,%r12), %rcx        # rcx = &dst[1][0]
    mov     %r13, %rdi              # rdi = interior row counter (n-2)

.Lrow:
    # rdx = &src[i][0], rcx = &dst[i][0]
    lea     (%rdx,%r12), %r10       # r10 = &src[i+1][0]
    mov     %rdx, %r11
    sub     %r12, %r11              # r11 = &src[i-1][0]
    xor     %eax, %eax              # rax = j-1 (element index in row)

    test    %r14, %r14
    jz      .Lscalar
.Lvec:                              # 4 doubles per iteration
    vmovupd 8(%rdx,%rax,8), %ymm0   # src[i][j]
    vmovupd (%rdx,%rax,8), %ymm1    # src[i][j-1]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 16(%rdx,%rax,8), %ymm1  # src[i][j+1]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10,%rax,8), %ymm1   # src[i+1][j]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r11,%rax,8), %ymm1   # src[i-1][j]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0     # * 0.2
    vmovupd %ymm0, 8(%rcx,%rax,8)   # dst[i][j]
    add     $4, %rax
    cmp     %r14, %rax
    jb      .Lvec

.Lscalar:
    cmp     %r13, %rax
    jae     .Lrowend
.Lscal:                             # remainder elements (0..3 per row)
    vmovsd  8(%rdx,%rax,8), %xmm0
    vmovsd  (%rdx,%rax,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  16(%rdx,%rax,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%r10,%rax,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%r11,%rax,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rcx,%rax,8)
    inc     %rax
    cmp     %r13, %rax
    jb      .Lscal

.Lrowend:
    add     %r12, %rdx              # next row
    add     %r12, %rcx
    dec     %rdi
    jnz     .Lrow

    xchg    %r8, %r9                # swap src/dst for next pass
    dec     %rbx
    jnz     .Lpass

.Ldone:
    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
