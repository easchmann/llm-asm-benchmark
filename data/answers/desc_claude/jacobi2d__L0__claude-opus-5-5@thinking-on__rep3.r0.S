    .section .rodata
    .align 8
.Lc02:
    .double 0.2

    .text

# One sweep: dst interior = 0.2 * 5-point stencil of src.
# Uses: r8 = n*8 (row stride in bytes), r14 = n-2 (interior size),
#       ymm15 = broadcast 0.2
# Clobbers: rax, r9, r10, r11, r12, r13, r15, ymm0
.macro SWEEP src, dst
    lea     8(\src,%r8), %r10          # &src[1*n + 1]
    lea     8(\dst,%r8), %r11          # &dst[1*n + 1]
    mov     %r14, %r9                  # row counter = n-2
.Lrow\@:
    lea     (%r10,%r8), %r12           # row below (i+1)
    mov     %r10, %r13
    sub     %r8, %r13                  # row above (i-1)
    xor     %eax, %eax                 # j offset = 0
.Lvec\@:
    lea     4(%rax), %r15
    cmp     %r14, %r15
    ja      .Lsca\@
    vmovupd (%r10,%rax,8), %ymm0       # centre
    vaddpd  -8(%r10,%rax,8), %ymm0, %ymm0   # + left
    vaddpd  8(%r10,%rax,8), %ymm0, %ymm0    # + right
    vaddpd  (%r12,%rax,8), %ymm0, %ymm0     # + below
    vaddpd  (%r13,%rax,8), %ymm0, %ymm0     # + above
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    add     $4, %rax
    jmp     .Lvec\@
.Lsca\@:
    cmp     %r14, %rax
    jae     .Lend\@
    vmovsd  (%r10,%rax,8), %xmm0
    vaddsd  -8(%r10,%rax,8), %xmm0, %xmm0
    vaddsd  8(%r10,%rax,8), %xmm0, %xmm0
    vaddsd  (%r12,%rax,8), %xmm0, %xmm0
    vaddsd  (%r13,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    inc     %rax
    jmp     .Lsca\@
.Lend\@:
    add     %r8, %r10
    add     %r8, %r11
    dec     %r9
    jnz     .Lrow\@
.endm

    .globl  jacobi2d
    .type   jacobi2d, @function
# void jacobi2d(long tsteps /*rdi*/, long n /*rsi*/, double *A /*rdx*/, double *B /*rcx*/)
jacobi2d:
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    lea     (,%rsi,8), %r8             # row stride in bytes
    lea     -2(%rsi), %r14             # interior size m = n-2
    vbroadcastsd .Lc02(%rip), %ymm15

    test    %rdi, %rdi
    jle     .Ldone
.Ltloop:
    SWEEP   %rdx, %rcx                 # B = stencil(A)
    SWEEP   %rcx, %rdx                 # A = stencil(B)
    dec     %rdi
    jnz     .Ltloop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret
    .size   jacobi2d, .-jacobi2d

    .section .note.GNU-stack,"",@progbits
