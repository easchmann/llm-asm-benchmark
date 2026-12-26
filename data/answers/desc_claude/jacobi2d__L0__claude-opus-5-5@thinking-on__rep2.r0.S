    .section .rodata
    .align 8
.Lc02:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Register use inside a sweep:
#   r8  = current src row pointer
#   r9  = current dst row pointer
#   rbx = src row below (i+1)
#   r13 = src row above (i-1)
#   r10 = remaining rows
#   r11 = n*8 (row stride in bytes)
#   r12 = n-1 (scalar loop limit on j)
#   r14 = n-4 (vector loop: continue while j < n-4, i.e. j+4 <= n-1)
#   rax = j
#   ymm15 = broadcast 0.2

.macro SWEEP src, dst
    lea     (\src,%r11), %r8
    lea     (\dst,%r11), %r9
    lea     -2(%rsi), %r10
1:
    lea     (%r8,%r11), %rbx
    mov     %r8, %r13
    sub     %r11, %r13
    mov     $1, %eax
2:
    cmp     %r14, %rax
    jge     3f
    vmovupd   (%r8,%rax,8), %ymm0
    vaddpd  -8(%r8,%rax,8), %ymm0, %ymm0
    vaddpd   8(%r8,%rax,8), %ymm0, %ymm0
    vaddpd    (%rbx,%rax,8), %ymm0, %ymm0
    vaddpd    (%r13,%rax,8), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rax,8)
    add     $4, %rax
    jmp     2b
3:
    cmp     %r12, %rax
    jge     4f
    vmovsd    (%r8,%rax,8), %xmm0
    vaddsd  -8(%r8,%rax,8), %xmm0, %xmm0
    vaddsd   8(%r8,%rax,8), %xmm0, %xmm0
    vaddsd    (%rbx,%rax,8), %xmm0, %xmm0
    vaddsd    (%r13,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)
    inc     %rax
    jmp     3b
4:
    add     %r11, %r8
    add     %r11, %r9
    dec     %r10
    jnz     1b
.endm

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    test    %rdi, %rdi
    jle     .Ldone
    cmp     $3, %rsi
    jl      .Ldone

    vbroadcastsd .Lc02(%rip), %ymm15
    lea     0(,%rsi,8), %r11
    lea     -1(%rsi), %r12
    lea     -4(%rsi), %r14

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

    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
