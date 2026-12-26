    .section .rodata
    .align 8
.Lpt2:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi2d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14

    test    %rdi, %rdi
    jle     .Ldone
    cmp     $3, %rsi
    jl      .Ldone

    mov     %rsi, %r13              # n
    mov     %rsi, %r10
    shl     $3, %r10                # row stride in bytes = 8*n

    mov     %rdx, %r8               # src = A
    mov     %rcx, %r9               # dst = B

    lea     -9(%r13), %r14
    shl     $3, %r14                # 8-wide limit: (n-9)*8   (signed)
    lea     -5(%r13), %rbx
    shl     $3, %rbx                # 4-wide limit: (n-5)*8   (signed)
    lea     -1(%r13), %r12
    shl     $3, %r12                # j exclusive byte bound: (n-1)*8

    vbroadcastsd .Lpt2(%rip), %ymm15

    lea     (%rdi,%rdi), %rdi       # number of half-steps = 2*tsteps

# ---------------------------------------------------------------- pass loop
.Lpass:
    mov     %r13, %r11
    sub     $2, %r11                # interior row count = n-2 (>= 1)

    mov     %r8, %rsi               # src row i-1  (i starts at 1)
    lea     (%r8,%r10), %rax        # src row i
    lea     (%rax,%r10), %rdx       # src row i+1
    lea     (%r9,%r10), %rbp        # dst row i

# ---------------------------------------------------------------- row loop
.Lrow:
    mov     $8, %rcx                # byte offset of j = 1

    cmp     %r14, %rcx
    jg      .Lchk4

    .align 16
.Lvec8:
    vmovupd (%rax,%rcx), %ymm0
    vmovupd 32(%rax,%rcx), %ymm1
    vaddpd  -8(%rax,%rcx), %ymm0, %ymm0
    vaddpd  24(%rax,%rcx), %ymm1, %ymm1
    vaddpd  8(%rax,%rcx), %ymm0, %ymm0
    vaddpd  40(%rax,%rcx), %ymm1, %ymm1
    vaddpd  (%rsi,%rcx), %ymm0, %ymm0
    vaddpd  32(%rsi,%rcx), %ymm1, %ymm1
    vaddpd  (%rdx,%rcx), %ymm0, %ymm0
    vaddpd  32(%rdx,%rcx), %ymm1, %ymm1
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm0, (%rbp,%rcx)
    vmovupd %ymm1, 32(%rbp,%rcx)
    add     $64, %rcx
    cmp     %r14, %rcx
    jle     .Lvec8

.Lchk4:
    cmp     %rbx, %rcx
    jg      .Ltail

    .align 16
.Lvec4:
    vmovupd (%rax,%rcx), %ymm0
    vaddpd  -8(%rax,%rcx), %ymm0, %ymm0
    vaddpd  8(%rax,%rcx), %ymm0, %ymm0
    vaddpd  (%rsi,%rcx), %ymm0, %ymm0
    vaddpd  (%rdx,%rcx), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp,%rcx)
    add     $32, %rcx
    cmp     %rbx, %rcx
    jle     .Lvec4

.Ltail:
    cmp     %r12, %rcx
    jge     .Lrowend

    .align 16
.Ltailloop:
    vmovsd  (%rax,%rcx), %xmm0
    vaddsd  -8(%rax,%rcx), %xmm0, %xmm0
    vaddsd  8(%rax,%rcx), %xmm0, %xmm0
    vaddsd  (%rsi,%rcx), %xmm0, %xmm0
    vaddsd  (%rdx,%rcx), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%rcx)
    add     $8, %rcx
    cmp     %r12, %rcx
    jl      .Ltailloop

.Lrowend:
    mov     %rax, %rsi              # advance the three source rows
    mov     %rdx, %rax
    add     %r10, %rdx
    add     %r10, %rbp              # advance dst row
    dec     %r11
    jnz     .Lrow

    xchg    %r8, %r9                # swap roles of A and B
    dec     %rdi
    jnz     .Lpass

    vzeroupper
.Ldone:
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
