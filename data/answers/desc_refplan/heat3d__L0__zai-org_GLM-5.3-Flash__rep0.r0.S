# heat3d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 System V, AVX (no AVX-512).

    .text
    .globl  heat3d
    .type   heat3d, @function
    .p2align 4
heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # %r15 = 8 * n * n  (bytes per i-plane)
    mov     %rsi, %r15
    imul    %rsi, %r15
    shl     $3, %r15

    # %rdi = 2 * tsteps  (number of half-steps)
    add     %rdi, %rdi

    # %ymm15 = 0.125 broadcast
    vbroadcastsd .Lc125(%rip), %ymm15

    # ---- one half-step: src = %rdx, dst = %rcx ----
.Lhalf:
    mov     %rsi, %r8
    sub     $2, %r8             # i = n-2, counting down to 1
.Liloop:
    mov     %rsi, %r9
    sub     $2, %r9             # j = n-2, counting down to 1
.Ljloop:
    # byte offset of line (i, j, 0)
    mov     %r8, %rax
    imul    %rsi, %rax          # i*n
    add     %r9, %rax           # i*n + j
    imul    %rsi, %rax          # (i*n + j)*n
    shl     $3, %rax            # * 8 bytes

    mov     %rax, %r14
    add     %rcx, %r14          # %r14 = destination line (i, j, 0)
    add     %rdx, %rax          # %rax = source line (i, j, 0)

    mov     %rax, %rbx
    sub     %r15, %rbx          # %rbx = source line (i-1, j, 0)
    lea     (%rax,%r15), %rbp   # %rbp = source line (i+1, j, 0)

    mov     %rsi, %r11
    shl     $3, %r11            # 8*n
    mov     %rax, %r12
    sub     %r11, %r12          # %r12 = source line (i, j-1, 0)
    lea     (%rax,%r11), %r13   # %r13 = source line (i, j+1, 0)

    # %r11 = vector end over k: 1 + ((n-2) & ~3)
    lea     -2(%rsi), %r11
    and     $-4, %r11
    inc     %r11

    mov     $1, %r10            # k = 1
    cmp     %r11, %r10
    jae     .Lscalar

    # ---- vector part over k (4 doubles per iteration) ----
    .p2align 4
.Lvec:
    # d_i = A[i+1] - 2*c + A[i-1]
    vmovupd (%rbp,%r10,8), %ymm0
    vmovupd (%rax,%r10,8), %ymm1
    vaddpd  %ymm1, %ymm1, %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vaddpd  (%rbx,%r10,8), %ymm0, %ymm0
    # d_j = A[j+1] - 2*c + A[j-1]
    vmovupd (%r13,%r10,8), %ymm2
    vmovupd (%rax,%r10,8), %ymm3
    vaddpd  %ymm3, %ymm3, %ymm3
    vsubpd  %ymm3, %ymm2, %ymm2
    vaddpd  (%r12,%r10,8), %ymm2, %ymm2
    # d_k = A[k+1] - 2*c + A[k-1]
    vmovupd 8(%rax,%r10,8), %ymm4
    vmovupd (%rax,%r10,8), %ymm5
    vaddpd  %ymm5, %ymm5, %ymm5
    vsubpd  %ymm5, %ymm4, %ymm4
    vaddpd  -8(%rax,%r10,8), %ymm4, %ymm4
    # result = ((0.125*d_i + 0.125*d_j) + 0.125*d_k) + c
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  (%rax,%r10,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%r10,8)

    add     $4, %r10
    cmp     %r11, %r10
    jb      .Lvec

    # ---- scalar remainder over k ----
.Lscalar:
    lea     -1(%rsi), %r11      # %r11 = n - 1
    cmp     %r11, %r10
    jae     .Lkdone

    .p2align 4
.Lsscan:
    # d_i
    vmovsd  (%rbp,%r10,8), %xmm0
    vmovsd  (%rax,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vaddsd  (%rbx,%r10,8), %xmm0, %xmm0
    # d_j
    vmovsd  (%r13,%r10,8), %xmm1
    vmovsd  (%rax,%r10,8), %xmm2
    vaddsd  %xmm2, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%r12,%r10,8), %xmm1, %xmm1
    # d_k
    vmovsd  8(%rax,%r10,8), %xmm2
    vmovsd  (%rax,%r10,8), %xmm3
    vaddsd  %xmm3, %xmm3, %xmm3
    vsubsd  %xmm3, %xmm2, %xmm2
    vaddsd  -8(%rax,%r10,8), %xmm2, %xmm2
    # result = ((0.125*d_i + 0.125*d_j) + 0.125*d_k) + c
    vmulsd  %xmm15, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  (%rax,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%r10,8)

    inc     %r10
    cmp     %r11, %r10
    jb      .Lsscan

.Lkdone:
    dec     %r9
    jnz     .Ljloop
    dec     %r8
    jnz     .Liloop

    # swap source and destination for the next half-step
    xchg    %rdx, %rcx
    dec     %rdi
    jnz     .Lhalf

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret

    .size   heat3d, .-heat3d

    .section .rodata
    .align  8
.Lc125:
    .double 0.125
