# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

    .section .rodata
    .align 8
.LC_fifth:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function

# One stencil sweep: dst(i,j) = 0.2*(src(i,j)+src(i,j-1)+src(i,j+1)+src(i+1,j)+src(i-1,j))
.macro SWEEP src, dst
    lea     (\src,%r8), %r9          # r9  = &src[1][0]
    lea     (\dst,%r8), %r10         # r10 = &dst[1][0]
    lea     -2(%rsi), %rbx           # row count = n-2
.Lrow\@:
    lea     (%r9,%r8), %r12          # row below (i+1)
    mov     %r9, %r13
    sub     %r8, %r13                # row above (i-1)
    mov     $1, %r11d                # j = 1
.Lvec\@:
    lea     4(%r11), %rax
    cmp     %r14, %rax               # need j+4 <= n-1
    jg      .Ltail\@
    vmovupd (%r9,%r11,8), %ymm0
    vaddpd  -8(%r9,%r11,8), %ymm0, %ymm0
    vaddpd  8(%r9,%r11,8), %ymm0, %ymm0
    vaddpd  (%r12,%r11,8), %ymm0, %ymm0
    vaddpd  (%r13,%r11,8), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%r11,8)
    mov     %rax, %r11
    jmp     .Lvec\@
.Ltail\@:
    cmp     %r14, %r11               # j < n-1 ?
    jge     .Lrowend\@
    vmovsd  (%r9,%r11,8), %xmm0
    vaddsd  -8(%r9,%r11,8), %xmm0, %xmm0
    vaddsd  8(%r9,%r11,8), %xmm0, %xmm0
    vaddsd  (%r12,%r11,8), %xmm0, %xmm0
    vaddsd  (%r13,%r11,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%r11,8)
    inc     %r11
    jmp     .Ltail\@
.Lrowend\@:
    add     %r8, %r9
    add     %r8, %r10
    dec     %rbx
    jnz     .Lrow\@
.endm

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    lea     0(,%rsi,8), %r8          # row stride in bytes
    lea     -1(%rsi), %r14           # j end (exclusive) = n-1
    vbroadcastsd .LC_fifth(%rip), %ymm15

.Ltstep:
    SWEEP   %rdx, %rcx               # B = stencil(A)
    SWEEP   %rcx, %rdx               # A = stencil(B)
    dec     %rdi
    jnz     .Ltstep

    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
