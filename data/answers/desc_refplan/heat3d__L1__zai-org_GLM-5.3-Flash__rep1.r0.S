# void heat3d(long tsteps, long n, double *A, double *B)
#
# 3-D heat stencil on n x n x n arrays (element (i,j,k) at (i*n+j)*n+k).
# Repeats tsteps full steps, each full step being two half-steps:
# first A -> B, then B -> A (source/destination pointers swapped).
# Only interior elements 1 <= i,j,k <= n-2 are written.
#
# GNU assembler, AT&T syntax, System V x86-64.  AVX (256-bit), no AVX-512.

    .section .rodata
    .align 8
.LC125:
    .double 0.125

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    vbroadcastsd .LC125(%rip), %ymm15     # ymm15 = 0.125 broadcast

    mov     %rsi, %r15
    imul    %rsi, %r15
    shl     $3, %r15                      # r15 = 8*n*n (bytes per i-plane)

    add     %rdi, %rdi                    # rdi = 2*tsteps half-steps

.Lhalf:
    mov     $1, %r8                       # r8 = i
.Liloop:
    mov     %rsi, %r11
    sub     $1, %r11                      # n-1
    cmp     %r11, %r8
    jae     .Lhalfdone                    # i >= n-1 -> plane done

    mov     $1, %r9                       # r9 = j
.Ljloop:
    mov     %rsi, %r11
    sub     $1, %r11
    cmp     %r11, %r9
    jae     .Ljdone                       # j >= n-1 -> row done

    # ---- compute the six line pointers for (i, j) ----
    mov     %r8, %rax
    imul    %rsi, %rax                    # i*n
    add     %r9, %rax                     # i*n + j
    imul    %rsi, %rax                    # (i*n + j)*n   (element offset)
    shl     $3, %rax                      # byte offset of line (i, j, 0)

    lea     (%rcx,%rax), %r14             # r14 = destination line
    add     %rdx, %rax                    # rax = source line

    mov     %rax, %rbx
    sub     %r15, %rbx                    # rbx = line i-1
    lea     (%rax,%r15), %rbp             # rbp = line i+1

    mov     %rsi, %r12
    shl     $3, %r12                      # 8*n
    lea     (%rax,%r12), %r13             # r13 = line j+1
    neg     %r12
    add     %rax, %r12                    # r12 = line j-1

    # ---- vector part over k: k = 1, 5, ... while k < 1 + ((n-2) & ~3) ----
    mov     %rsi, %r11
    sub     $2, %r11                      # n - 2
    and     $-4, %r11                     # 4*((n-2)/4)
    inc     %r11                          # 1 + ((n-2) & -4)
    mov     $1, %r10                      # r10 = k
.Lvec:
    cmp     %r11, %r10
    jae     .Lscalar

    vmovupd (%rax,%r10,8), %ymm0          # c
    vaddpd  %ymm0, %ymm0, %ymm5           # 2c

    # d_i = (line i+1) - 2c + (line i-1)
    vmovupd (%rbp,%r10,8), %ymm1
    vsubpd  %ymm5, %ymm1, %ymm1
    vaddpd  (%rbx,%r10,8), %ymm1, %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0           # acc = c + 0.125*d_i

    # d_j = (line j+1) - 2c + (line j-1)
    vmovupd (%r13,%r10,8), %ymm2
    vsubpd  %ymm5, %ymm2, %ymm2
    vaddpd  (%r12,%r10,8), %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0           # + 0.125*d_j

    # d_k = (k+1) - 2c + (k-1)
    vmovupd 8(%rax,%r10,8), %ymm3
    vsubpd  %ymm5, %ymm3, %ymm3
    vaddpd  -8(%rax,%r10,8), %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0           # + 0.125*d_k

    vmovupd %ymm0, (%r14,%r10,8)
    add     $4, %r10
    jmp     .Lvec

    # ---- scalar part over k: while k < n-1 ----
.Lscalar:
    mov     %rsi, %r11
    sub     $1, %r11                      # n-1 (loop while k < n-1)
.Lsc:
    cmp     %r11, %r10
    jae     .Ljnext

    vmovsd  (%rax,%r10,8), %xmm0          # c
    vaddsd  %xmm0, %xmm0, %xmm5           # 2c

    vmovsd  (%rbp,%r10,8), %xmm1
    vsubsd  %xmm5, %xmm1, %xmm1
    vaddsd  (%rbx,%r10,8), %xmm1, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  (%r13,%r10,8), %xmm2
    vsubsd  %xmm5, %xmm2, %xmm2
    vaddsd  (%r12,%r10,8), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    vmovsd  8(%rax,%r10,8), %xmm3
    vsubsd  %xmm5, %xmm3, %xmm3
    vaddsd  -8(%rax,%r10,8), %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    vmovsd  %xmm0, (%r14,%r10,8)
    inc     %r10
    jmp     .Lsc

.Ljnext:
    inc     %r9
    jmp     .Ljloop
.Ljdone:
    inc     %r8
    jmp     .Liloop

.Lhalfdone:
    xchg    %rdx, %rcx                    # swap source / destination
    dec     %rdi
    jnz     .Lhalf

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size heat3d, .-heat3d
