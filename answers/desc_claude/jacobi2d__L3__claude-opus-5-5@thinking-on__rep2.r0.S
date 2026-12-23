# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

    .section .rodata
    .align 8
.Lc02:
    .double 0.2

    .text

# One sweep: dst[i][j] = 0.2*(src[i][j]+src[i][j-1]+src[i][j+1]+src[i+1][j]+src[i-1][j])
.macro SWEEP src, dst
    lea     (\src,%r8), %rax        # src row 1
    lea     (\dst,%r8), %r10        # dst row 1
    mov     %rbx, %r11              # number of interior rows
1:
    lea     8(%rax), %r12           # &src[i][1]
    lea     8(%r10), %r13           # &dst[i][1]
    mov     %rbx, %r14              # interior columns
    cmp     $4, %r14
    jb      3f
2:
    vmovupd (%r12), %ymm0
    vaddpd  -8(%r12), %ymm0, %ymm0
    vaddpd  8(%r12), %ymm0, %ymm0
    vaddpd  (%r12,%r8), %ymm0, %ymm0
    vaddpd  (%r12,%r9), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r13)
    add     $32, %r12
    add     $32, %r13
    sub     $4, %r14
    cmp     $4, %r14
    jae     2b
3:
    test    %r14, %r14
    jz      5f
4:
    vmovsd  (%r12), %xmm0
    vaddsd  -8(%r12), %xmm0, %xmm0
    vaddsd  8(%r12), %xmm0, %xmm0
    vaddsd  (%r12,%r8), %xmm0, %xmm0
    vaddsd  (%r12,%r9), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13)
    add     $8, %r12
    add     $8, %r13
    dec     %r14
    jnz     4b
5:
    add     %r8, %rax
    add     %r8, %r10
    dec     %r11
    jnz     1b
.endm

    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    lea     (,%rsi,8), %r8          # row stride in bytes
    mov     %r8, %r9
    neg     %r9                     # negative row stride
    lea     -2(%rsi), %rbx          # interior size m = n-2
    vbroadcastsd .Lc02(%rip), %ymm15

.Ltloop:
    SWEEP   %rdx, %rcx              # A -> B
    SWEEP   %rcx, %rdx              # B -> A
    dec     %rdi
    jnz     .Ltloop

    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .note.GNU-stack,"",@progbits
