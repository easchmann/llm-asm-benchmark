    .text
    .section .rodata
    .align 8
.Lc02:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

# One sweep: dst[i][j] = 0.2*(src[c]+src[l]+src[r]+src[down]+src[up])
# Registers used:
#   r8  = rowbytes (n*8), rsi = -rowbytes, rbx = n-2
#   r12 = src row pointer (elem j=1), r13 = dst row pointer
#   r9  = row counter, rax = src ptr, r10 = dst ptr, r11 = col counter
.macro SWEEP src, dst
    lea     8(\src,%r8), %r12
    lea     8(\dst,%r8), %r13
    mov     %rbx, %r9
1:
    mov     %r12, %rax
    mov     %r13, %r10
    mov     %rbx, %r11
    cmp     $4, %r11
    jb      3f
2:
    vmovupd (%rax), %ymm0
    vaddpd  -8(%rax), %ymm0, %ymm0
    vaddpd  8(%rax), %ymm0, %ymm0
    vaddpd  (%rax,%r8), %ymm0, %ymm0
    vaddpd  (%rax,%rsi), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r10)
    add     $32, %rax
    add     $32, %r10
    sub     $4, %r11
    cmp     $4, %r11
    jae     2b
3:
    test    %r11, %r11
    jz      5f
4:
    vmovsd  (%rax), %xmm0
    vaddsd  -8(%rax), %xmm0, %xmm0
    vaddsd  8(%rax), %xmm0, %xmm0
    vaddsd  (%rax,%r8), %xmm0, %xmm0
    vaddsd  (%rax,%rsi), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10)
    add     $8, %rax
    add     $8, %r10
    dec     %r11
    jnz     4b
5:
    add     %r8, %r12
    add     %r8, %r13
    dec     %r9
    jnz     1b
.endm

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13

    test    %rdi, %rdi
    jle     .Ldone

    lea     -2(%rsi), %rbx          # m = n-2 interior count
    lea     (,%rsi,8), %r8          # rowbytes
    mov     %r8, %rsi
    neg     %rsi                    # -rowbytes

    vbroadcastsd .Lc02(%rip), %ymm15

.Ltloop:
    SWEEP   %rdx, %rcx              # B from A
    SWEEP   %rcx, %rdx              # A from B
    dec     %rdi
    jnz     .Ltloop

    vzeroupper
.Ldone:
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
