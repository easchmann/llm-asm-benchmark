    .text
    .globl jacobi2d
    .type  jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Lret
    cmp     $3, %rsi
    jl      .Lret

    mov     %rdi, %r15              # tsteps
    mov     %rsi, %r14              # n
    mov     %rdx, %r12              # A
    mov     %rcx, %r13              # B

    lea     0(,%r14,8), %rbx        # row stride in bytes = n*8

    vbroadcastsd .Lfifth(%rip), %ymm7
    vmovsd  .Lfifth(%rip), %xmm8

.Ltime_loop:
    # sweep A -> B
    mov     %r12, %rdi
    mov     %r13, %rsi
    mov     $1, %r8d
    jmp     .Lsweep
.Lret1:
    # sweep B -> A
    mov     %r13, %rdi
    mov     %r12, %rsi
    mov     $2, %r8d
    jmp     .Lsweep
.Lret2:
    dec     %r15
    jnz     .Ltime_loop

.Lret:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

# ------------------------------------------------------------------
# Sweep body (inlined via jump, since we may not emit calls).
#   in:  rdi = src base, rsi = dst base
#        rbx = row stride bytes, r14 = n, r8d = return tag
#   out: dst interior = 0.2 * 5-point stencil of src
#   clobbers rax rcx rdx r9 r10 r11 ymm0-ymm6 xmm0-xmm6
# ------------------------------------------------------------------
.Lsweep:
    mov     %r14, %r11
    sub     $2, %r11                # interior row count

    mov     %rdi, %r9               # r9  = &src[i-1][0], i starts at 1
    lea     (%rsi,%rbx), %r10       # r10 = &dst[i][0]

.Lrow_loop:
    lea     (%r9,%rbx), %rdx        # rdx = &src[i][0]
    lea     (%r9,%rbx,2), %rcx      # rcx = &src[i+1][0]

    mov     $1, %rax                # column index j
    mov     %r14, %rdi
    sub     $5, %rdi                # last j with a full 4-wide vector: j <= n-5

.Lvec_loop:
    cmp     %rdi, %rax
    jg      .Lscalar_loop

    vmovupd -8(%rdx,%rax,8), %ymm0  # src[i][j-1]
    vaddpd    (%rdx,%rax,8), %ymm0, %ymm0   # + src[i][j]
    vaddpd   8(%rdx,%rax,8), %ymm0, %ymm0   # + src[i][j+1]
    vaddpd    (%r9,%rax,8),  %ymm0, %ymm0   # + src[i-1][j]
    vaddpd    (%rcx,%rax,8), %ymm0, %ymm0   # + src[i+1][j]
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rax,8)

    add     $4, %rax
    jmp     .Lvec_loop

.Lscalar_loop:
    mov     %r14, %rdi
    sub     $2, %rdi                # last interior column = n-2
    cmp     %rdi, %rax
    jg      .Lrow_next

    vmovsd  -8(%rdx,%rax,8), %xmm0
    vaddsd    (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd   8(%rdx,%rax,8), %xmm0, %xmm0
    vaddsd    (%r9,%rax,8),  %xmm0, %xmm0
    vaddsd    (%rcx,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rax,8)

    inc     %rax
    jmp     .Lscalar_loop

.Lrow_next:
    add     %rbx, %r9
    add     %rbx, %r10
    dec     %r11
    jnz     .Lrow_loop

    vzeroupper
    cmp     $1, %r8d
    je      .Lret1
    jmp     .Lret2

    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align  8
.Lfifth:
    .double 0.2
