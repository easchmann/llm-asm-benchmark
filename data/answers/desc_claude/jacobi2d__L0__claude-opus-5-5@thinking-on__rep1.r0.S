    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B

# SWEEP src, dst : dst[interior] = 0.2*(c + l + r + down + up) of src
.macro SWEEP src, dst
    lea     (\src,%r8), %rax        # src row i = 1
    lea     (\dst,%r8), %rbx        # dst row i = 1
    lea     (%rax,%r8), %r14        # src row i+1
    mov     \src, %r15              # src row i-1
    mov     %rsi, %r9
    sub     $2, %r9                 # number of interior rows
.Lrow\@:
    mov     $1, %r10                # j = 1
.Lvec\@:
    cmp     %r13, %r10              # while j <= n-5  (j+3 <= n-2)
    jg      .Lscal\@
    vmovupd (%rax,%r10,8), %ymm0
    vaddpd  -8(%rax,%r10,8), %ymm0, %ymm0
    vaddpd  8(%rax,%r10,8), %ymm0, %ymm0
    vaddpd  (%r14,%r10,8), %ymm0, %ymm0
    vaddpd  (%r15,%r10,8), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%r10,8)
    add     $4, %r10
    jmp     .Lvec\@
.Lscal\@:
    cmp     %r12, %r10              # while j < n-1
    jge     .Lrowend\@
    vmovsd  (%rax,%r10,8), %xmm0
    vaddsd  -8(%rax,%r10,8), %xmm0, %xmm0
    vaddsd  8(%rax,%r10,8), %xmm0, %xmm0
    vaddsd  (%r14,%r10,8), %xmm0, %xmm0
    vaddsd  (%r15,%r10,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%r10,8)
    inc     %r10
    jmp     .Lscal\@
.Lrowend\@:
    add     %r8, %rax
    add     %r8, %rbx
    add     %r8, %r14
    add     %r8, %r15
    dec     %r9
    jnz     .Lrow\@
.endm

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone
    cmp     $3, %rsi
    jl      .Ldone

    lea     0(,%rsi,8), %r8         # row stride in bytes
    lea     -1(%rsi), %r12          # n-1 (scalar limit)
    lea     -5(%rsi), %r13          # n-5 (vector limit)
    vbroadcastsd .Lfifth(%rip), %ymm15

.Ltloop:
    SWEEP   %rdx, %rcx              # B = f(A)
    SWEEP   %rcx, %rdx              # A = f(B)
    dec     %rdi
    jnz     .Ltloop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align  8
.Lfifth:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
