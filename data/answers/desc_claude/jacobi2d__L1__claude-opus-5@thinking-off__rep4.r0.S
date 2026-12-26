    .section .rodata
    .align 8
.Lc02:
    .double 0.2

    .text
    .globl jacobi2d
    .type  jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Persistent registers:
#   r15 = remaining tsteps
#   r14 = n
#   rbx = row stride in bytes (n*8)
#   r12 = A, r13 = B
#   ymm15 = broadcast 0.2
#
# Sweep entry: rax = src base, rcx = dst base

.macro SWEEP
    mov     %r14, %r10
    sub     $2, %r10                # interior rows (n-2) >= 1

    lea     (%rax,%rbx), %r8        # &src[1][0]
    lea     (%rcx,%rbx), %r9        # &dst[1][0]

9001:                               # ---- row loop ----
    lea     8(%r8), %rsi            # &src[i][1]
    lea     8(%r9), %rdi            # &dst[i][1]
    mov     %r14, %r11
    sub     $2, %r11                # interior cols (n-2) >= 1
    xor     %rdx, %rdx              # byte offset within row

    cmp     $4, %r11
    jb      9003f

9002:                               # ---- vector loop, 4 doubles ----
    vmovupd (%rsi,%rdx), %ymm0              # A[i][j]
    vaddpd  -8(%rsi,%rdx), %ymm0, %ymm0     # + A[i][j-1]
    vaddpd  8(%rsi,%rdx), %ymm0, %ymm0      # + A[i][j+1]
    mov     %rsi, %rax
    sub     %rbx, %rax
    vaddpd  (%rax,%rdx), %ymm0, %ymm0       # + A[i-1][j]
    lea     (%rsi,%rbx), %rax
    vaddpd  (%rax,%rdx), %ymm0, %ymm0       # + A[i+1][j]
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rdx)
    add     $32, %rdx
    sub     $4, %r11
    cmp     $4, %r11
    jae     9002b

9003:
    test    %r11, %r11
    jz      9005f

9004:                               # ---- scalar tail ----
    vmovsd  (%rsi,%rdx), %xmm0
    vaddsd  -8(%rsi,%rdx), %xmm0, %xmm0
    vaddsd  8(%rsi,%rdx), %xmm0, %xmm0
    mov     %rsi, %rax
    sub     %rbx, %rax
    vaddsd  (%rax,%rdx), %xmm0, %xmm0
    lea     (%rsi,%rbx), %rax
    vaddsd  (%rax,%rdx), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rdx)
    add     $8, %rdx
    dec     %r11
    jnz     9004b

9005:
    add     %rbx, %r8
    add     %rbx, %r9
    dec     %r10
    jnz     9001b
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

    mov     %rdi, %r15              # tsteps
    mov     %rsi, %r14              # n
    mov     %rdx, %r12              # A
    mov     %rcx, %r13              # B

    mov     %r14, %rbx
    shl     $3, %rbx                # row stride in bytes

    vbroadcastsd .Lc02(%rip), %ymm15

.Ltime_loop:
    mov     %r12, %rax              # src = A
    mov     %r13, %rcx              # dst = B
    SWEEP

    mov     %r13, %rax              # src = B
    mov     %r12, %rcx              # dst = A
    SWEEP

    dec     %r15
    jnz     .Ltime_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
