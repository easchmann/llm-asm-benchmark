    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone

    mov     %rsi, %r12              # n
    mov     %rsi, %r13
    shl     $3, %r13                # row stride in bytes = n*8
    mov     %rdx, %r14              # A
    mov     %rcx, %r15              # B
    mov     %rdi, %rbx              # tsteps

    mov     %r12, %rsi
    sub     $2, %rsi                # m = n-2 (interior extent)
    jle     .Ldone                  # n >= 3 so m >= 1; guard anyway

    vbroadcastsd .Lc02(%rip), %ymm15

.Ltloop:
    # ---- half step 1: src = A, dst = B ----
    mov     %r14, %r8               # src
    mov     %r15, %r9               # dst
    lea     .Lret1(%rip), %r10
    jmp     .Lkernel
.Lret1:
    # ---- half step 2: src = B, dst = A ----
    mov     %r15, %r8
    mov     %r14, %r9
    lea     .Lret2(%rip), %r10
    jmp     .Lkernel
.Lret2:
    dec     %rbx
    jnz     .Ltloop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

# ---------------------------------------------------------------
# Kernel (tail-jump "subroutine", no call instruction used)
#  in : r8 = src base, r9 = dst base, r10 = return label
#       r12 = n, r13 = n*8, rsi = m = n-2, ymm15 = {0.2,...}
#  out: rax,rcx,rdx,rdi,r11 clobbered; ymm0-ymm4 clobbered
# ---------------------------------------------------------------
.Lkernel:
    # rax = &src[1*n], rcx = &dst[1*n]
    lea     (%r8,%r13), %rax
    lea     (%r9,%r13), %rcx
    mov     %rsi, %r11              # remaining rows = m

    mov     %rsi, %rdi
    and     $-4, %rdi               # vector trip count (multiple of 4)

.Lrow:
    xor     %rdx, %rdx              # j = 0 (column index base, real col = j+1)
    test    %rdi, %rdi
    jz      .Lscalar

.Lvec:
    lea     8(,%rdx,8), %r8         # byte offset of column (j+1)
    vmovupd (%rax,%r8), %ymm0                   # center
    vaddpd  -8(%rax,%r8), %ymm0, %ymm0          # left
    vaddpd  8(%rax,%r8), %ymm0, %ymm0           # right
    lea     (%rax,%r13), %r9
    vaddpd  (%r9,%r8), %ymm0, %ymm0             # down (i+1)
    mov     %rax, %r9
    sub     %r13, %r9
    vaddpd  (%r9,%r8), %ymm0, %ymm0             # up (i-1)
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r8)

    add     $4, %rdx
    cmp     %rdi, %rdx
    jb      .Lvec

.Lscalar:
    cmp     %rsi, %rdx
    jae     .Lrownext

.Lsc_loop:
    lea     8(,%rdx,8), %r8
    vmovsd  (%rax,%r8), %xmm0
    vaddsd  -8(%rax,%r8), %xmm0, %xmm0
    vaddsd  8(%rax,%r8), %xmm0, %xmm0
    lea     (%rax,%r13), %r9
    vaddsd  (%r9,%r8), %xmm0, %xmm0
    mov     %rax, %r9
    sub     %r13, %r9
    vaddsd  (%r9,%r8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r8)

    inc     %rdx
    cmp     %rsi, %rdx
    jb      .Lsc_loop

.Lrownext:
    add     %r13, %rax
    add     %r13, %rcx
    dec     %r11
    jnz     .Lrow

    jmp     *%r10

    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.Lc02:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
