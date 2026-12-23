    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Registers used inside SWEEP:
#   r8  = row stride in bytes (n*8)
#   r12 = n-1 (exclusive upper bound for interior i and j)
#   r9  = i
#   r10 = &src[i][0], r11 = &dst[i][0]
#   r13 = &src[i+1][0], r14 = &src[i-1][0]
#   rax = j, rbx = scratch
#   ymm15 = broadcast 0.2

.macro SWEEP src, dst
    lea     (\src,%r8), %r10
    lea     (\dst,%r8), %r11
    mov     $1, %r9
1:
    lea     (%r10,%r8), %r13
    mov     %r10, %r14
    sub     %r8, %r14
    mov     $1, %rax
2:
    lea     4(%rax), %rbx
    cmp     %r12, %rbx
    jg      3f
    vmovupd (%r10,%rax,8), %ymm0
    vaddpd  -8(%r10,%rax,8), %ymm0, %ymm0
    vaddpd  8(%r10,%rax,8), %ymm0, %ymm0
    vaddpd  (%r13,%rax,8), %ymm0, %ymm0
    vaddpd  (%r14,%rax,8), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    add     $4, %rax
    jmp     2b
3:
    cmp     %r12, %rax
    jge     4f
    vmovsd  (%r10,%rax,8), %xmm0
    vaddsd  -8(%r10,%rax,8), %xmm0, %xmm0
    vaddsd  8(%r10,%rax,8), %xmm0, %xmm0
    vaddsd  (%r13,%rax,8), %xmm0, %xmm0
    vaddsd  (%r14,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    inc     %rax
    jmp     3b
4:
    add     %r8, %r10
    add     %r8, %r11
    inc     %r9
    cmp     %r12, %r9
    jl      1b
.endm

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    vbroadcastsd .Lc02(%rip), %ymm15
    lea     0(,%rsi,8), %r8
    lea     -1(%rsi), %r12

    test    %rdi, %rdi
    jle     .Ldone

.Ltloop:
    SWEEP   %rdx, %rcx
    SWEEP   %rcx, %rdx
    dec     %rdi
    jnz     .Ltloop

.Ldone:
    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align  8
.Lc02:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
