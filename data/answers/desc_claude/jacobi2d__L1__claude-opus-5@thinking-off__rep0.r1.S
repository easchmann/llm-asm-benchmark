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

.Ltime_loop:
    # sweep A -> B
    mov     %r12, %r8
    mov     %r13, %r9
    mov     $1, %edi
    jmp     .Lsweep
.Lret1:
    # sweep B -> A
    mov     %r13, %r8
    mov     %r12, %r9
    mov     $2, %edi
    jmp     .Lsweep
.Lret2:
    dec     %r15
    jnz     .Ltime_loop

.Lret:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

# ------------------------------------------------------------------
# Sweep body (inlined via jump; no calls are emitted).
#   in:  r8 = src base, r9 = dst base
#        rbx = row stride bytes, r14 = n, edi = return tag
#   out: dst interior = 0.2 * 5-point stencil of src
#   preserves: rbx r12 r13 r14 r15 edi
#   clobbers:  rax rcx rdx rsi r8 r9 r10 r11 ymm0 ymm1 ymm2
# ------------------------------------------------------------------
.Lsweep:
    # Load the multiplier fresh each sweep (ymm2 full 256-bit broadcast).
    vbroadcastsd .Lfifth(%rip), %ymm2

    mov     %r14, %r11
    sub     $2, %r11                # interior row count = n-2

    mov     %r8, %r10               # r10 = &src[i-1][0], i starts at 1
    add     %rbx, %r9               # r9  = &dst[i][0]

    mov     %r14, %rsi
    sub     $5, %rsi                # last j starting a full 4-wide vector
    mov     %r14, %r8
    sub     $2, %r8                 # last interior column = n-2

.Lrow_loop:
    lea     (%r10,%rbx), %rdx       # rdx = &src[i][0]
    lea     (%r10,%rbx,2), %rcx     # rcx = &src[i+1][0]

    mov     $1, %rax                # column index j

.Lvec_loop:
    cmp     %rsi, %rax
    jg      .Lscalar_loop

    vmovupd -8(%rdx,%rax,8), %ymm0          # src[i][j-1]
    vaddpd    (%rdx,%rax,8), %ymm0, %ymm0   # + src[i][j]
    vaddpd   8(%rdx,%rax,8), %ymm0, %ymm0   # + src[i][j+1]
    vaddpd    (%r10,%rax,8), %ymm0, %ymm0   # + src[i-1][j]
    vaddpd    (%rcx,%rax,8), %ymm0, %ymm0   # + src[i+1][j]
    vmulpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rax,8)

    add     $4, %rax
    jmp     .Lvec_loop

.Lscalar_loop:
    cmp     %r8, %rax
    jg      .Lrow_next

    vmovsd  -8(%rdx,%rax,8), %xmm0
    vaddsd    (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd   8(%rdx,%rax,8), %xmm0, %xmm0
    vaddsd    (%r10,%rax,8), %xmm0, %xmm0
    vaddsd    (%rcx,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)

    inc     %rax
    jmp     .Lscalar_loop

.Lrow_next:
    add     %rbx, %r10
    add     %rbx, %r9
    dec     %r11
    jnz     .Lrow_loop

    cmp     $1, %edi
    je      .Lret1
    jmp     .Lret2

    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align  8
.Lfifth:
    .double 0.2
