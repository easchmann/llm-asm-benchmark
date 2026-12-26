    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi=tsteps, rsi=n, rdx=A, rcx=B

jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r14
    pushq   %r15

    cmpq    $3, %rsi
    jl      .Ldone
    cmpq    $1, %rdi
    jl      .Ldone

    vbroadcastsd .LC0(%rip), %ymm15

    movq    %rdi, %rbx              # rbx = t loop counter
    movq    %rsi, %r11              # r11 = n
    movq    %rdx, %r8               # r8  = A base
    movq    %rcx, %r9               # r9  = B base

    movq    %r11, %r10
    shlq    $3, %r10                # r10 = row byte stride = n*8

.Lt_loop:
    # ==================== Half-step 1: B from A ====================
    movq    $1, %r14                # r14 = i = 1
.Lrow1:
    movq    %r11, %rax
    subq    $1, %rax                # rax = n-1
    cmpq    %rax, %r14              # while i < n-1 (i <= n-2)
    jge     .Lrow1done

    movq    %r14, %rax
    imulq   %r11, %rax
    shlq    $3, %rax                # rax = i*n*8

    # 4 base pointers at column j=1
    leaq    8(%r8, %rax), %rdi      # rdi = &A[i][1]      (center cursor)
    leaq    8(%r8, %rax), %rsi
    addq    %r10, %rsi              # rsi = &A[i+1][1]    (down)
    leaq    8(%r8, %rax), %r15
    subq    %r10, %r15              # r15 = &A[i-1][1]    (up)
    leaq    8(%r9, %rax), %rdx      # rdx = &B[i][1]      (dest)

    movq    %r11, %rcx
    subq    $2, %rcx                # rcx = n-2 columns

.Lcol1:
    cmpq    $4, %rcx
    jl      .Lcol1_scalar

    vmovupd   (%rdi), %ymm0          # A[i][j .. j+3]
    vmovupd   -8(%rdi), %ymm1        # A[i][j-1 .. j+2]
    vmovupd   8(%rdi), %ymm2         # A[i][j+1 .. j+4]
    vmovupd   (%rsi), %ymm3          # A[i+1][j .. j+3]
    vmovupd   (%r15), %ymm4          # A[i-1][j .. j+3]

    vaddpd    %ymm1, %ymm0, %ymm5
    vaddpd    %ymm2, %ymm5, %ymm5
    vaddpd    %ymm3, %ymm5, %ymm5
    vaddpd    %ymm4, %ymm5, %ymm5
    vmulpd    %ymm15, %ymm5, %ymm5
    vmovupd   %ymm5, (%rdx)

    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %r15
    addq    $32, %rdx
    subq    $4, %rcx
    jmp     .Lcol1

.Lcol1_scalar:
    testq   %rcx, %rcx
    jz      .Lcol1_done

    movsd   (%rdi), %xmm0
    movsd   -8(%rdi), %xmm1
    movsd   8(%rdi), %xmm2
    movsd   (%rsi), %xmm3
    movsd   (%r15), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    movsd   .LC0(%rip), %xmm5
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, (%rdx)

    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %r15
    addq    $8, %rdx
    decq    %rcx
    jmp     .Lcol1_scalar

.Lcol1_done:
    incq    %r14
    jmp     .Lrow1
.Lrow1done:

    # ==================== Half-step 2: A from B ====================
    movq    $1, %r14
.Lrow2:
    movq    %r11, %rax
    subq    $1, %rax
    cmpq    %rax, %r14
    jge     .Lrow2done

    movq    %r14, %rax
    imulq   %r11, %rax
    shlq    $3, %rax

    leaq    8(%r9, %rax), %rdi      # rdi = &B[i][1]
    leaq    8(%r9, %rax), %rsi
    addq    %r10, %rsi              # rsi = &B[i+1][1]
    leaq    8(%r9, %rax), %r15
    subq    %r10, %r15              # r15 = &B[i-1][1]
    leaq    8(%r8, %rax), %rdx      # rdx = &A[i][1]

    movq    %r11, %rcx
    subq    $2, %rcx

.Lcol2:
    cmpq    $4, %rcx
    jl      .Lcol2_scalar

    vmovupd   (%rdi), %ymm0
    vmovupd   -8(%rdi), %ymm1
    vmovupd   8(%rdi), %ymm2
    vmovupd   (%rsi), %ymm3
    vmovupd   (%r15), %ymm4

    vaddpd    %ymm1, %ymm0, %ymm5
    vaddpd    %ymm2, %ymm5, %ymm5
    vaddpd    %ymm3, %ymm5, %ymm5
    vaddpd    %ymm4, %ymm5, %ymm5
    vmulpd    %ymm15, %ymm5, %ymm5
    vmovupd   %ymm5, (%rdx)

    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %r15
    addq    $32, %rdx
    subq    $4, %rcx
    jmp     .Lcol2

.Lcol2_scalar:
    testq   %rcx, %rcx
    jz      .Lcol2_done

    movsd   (%rdi), %xmm0
    movsd   -8(%rdi), %xmm1
    movsd   8(%rdi), %xmm2
    movsd   (%rsi), %xmm3
    movsd   (%r15), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    movsd   .LC0(%rip), %xmm5
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, (%rdx)

    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %r15
    addq    $8, %rdx
    decq    %rcx
    jmp     .Lcol2_scalar

.Lcol2_done:
    incq    %r14
    jmp     .Lrow2
.Lrow2done:

    decq    %rbx
    jnz     .Lt_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.LC0:
    .double 0.2
