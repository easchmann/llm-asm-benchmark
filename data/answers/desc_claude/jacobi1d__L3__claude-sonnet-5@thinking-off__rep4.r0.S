# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Repeat tsteps times:
#   for i in 1..n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
#   for i in 1..n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0

    .text
    .globl jacobi1d
    .type jacobi1d,@function

jacobi1d:
    # Save args
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    cmp     $3, %rsi
    jl      .Ldone_all

    # count = n - 2  (number of interior elements)
    mov     %rsi, %r8
    sub     $2, %r8
    cmp     $0, %r8
    jle     .Ldone_all

    vmovsd  .Lthird(%rip), %xmm15   # xmm15 = 1/3 broadcast scalar
    vbroadcastsd .Lthird(%rip), %ymm15

    mov     %rdi, %r15       # r15 = tsteps counter
    test    %r15, %r15
    jle     .Ldone_all

.Ltstep_loop:
    # ---- Pass 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 for i=1..n-2 ----
    mov     %rdx, %rax       # rax = A base
    mov     %rcx, %rbx       # rbx = B base
    mov     %r8, %r9         # r9 = remaining count
    lea     8(%rax), %r10    # r10 -> A[1]        (points to A[i-1+1]=A[i])
    lea     8(%rbx), %r11    # r11 -> B[1]

    # We'll compute using pointers:
    # p_prev = &A[0], p_cur = &A[1], p_next = &A[2]
    mov     %rax, %r12       # r12 -> A[i-1], start at A[0]
    lea     8(%rax), %r13    # r13 -> A[i],   start at A[1]
    lea     16(%rax), %r14  # r14 -> A[i+1], start at A[2]
    mov     %r11, %rbp       # rbp -> B[i], start at B[1]

.Lpass1_vec_loop:
    cmp     $4, %r9
    jl      .Lpass1_scalar_loop

    vmovupd (%r12), %ymm0      # A[i-1 .. i-1+3]
    vmovupd (%r13), %ymm1      # A[i .. i+3]
    vmovupd (%r14), %ymm2      # A[i+1 .. i+1+3]
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm3, (%rbp)

    add     $32, %r12
    add     $32, %r13
    add     $32, %r14
    add     $32, %rbp
    sub     $4, %r9
    jmp     .Lpass1_vec_loop

.Lpass1_scalar_loop:
    test    %r9, %r9
    jz      .Lpass1_done

    vmovsd  (%r12), %xmm0
    vmovsd  (%r13), %xmm1
    vmovsd  (%r14), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vmovsd  %xmm3, (%rbp)

    add     $8, %r12
    add     $8, %r13
    add     $8, %r14
    add     $8, %rbp
    dec     %r9
    jmp     .Lpass1_scalar_loop

.Lpass1_done:
    vzeroupper_check:
    # ---- Pass 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 for i=1..n-2 ----
    mov     %rcx, %rax       # rax = B base
    mov     %rdx, %rbx       # rbx = A base (dest)
    mov     %r8, %r9         # r9 = remaining count

    mov     %rax, %r12       # r12 -> B[i-1], start at B[0]
    lea     8(%rax), %r13    # r13 -> B[i],   start at B[1]
    lea     16(%rax), %r14  # r14 -> B[i+1], start at B[2]
    lea     8(%rbx), %rbp    # rbp -> A[i], start at A[1]

.Lpass2_vec_loop:
    cmp     $4, %r9
    jl      .Lpass2_scalar_loop

    vmovupd (%r12), %ymm0
    vmovupd (%r13), %ymm1
    vmovupd (%r14), %ymm2
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm3, (%rbp)

    add     $32, %r12
    add     $32, %r13
    add     $32, %r14
    add     $32, %rbp
    sub     $4, %r9
    jmp     .Lpass2_vec_loop

.Lpass2_scalar_loop:
    test    %r9, %r9
    jz      .Lpass2_done

    vmovsd  (%r12), %xmm0
    vmovsd  (%r13), %xmm1
    vmovsd  (%r14), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vmovsd  %xmm3, (%rbp)

    add     $8, %r12
    add     $8, %r13
    add     $8, %r14
    add     $8, %rbp
    dec     %r9
    jmp     .Lpass2_scalar_loop

.Lpass2_done:
    dec     %r15
    jnz     .Ltstep_loop

.Ldone_all:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 32
.Lthird:
    .double 0.3333333333333333
