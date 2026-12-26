# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Repeat tsteps times:
#   for i in 1..n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
#   for i in 1..n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0

.globl jacobi1d
.type jacobi1d,@function

jacobi1d:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov %rdi, %r8          # r8 = tsteps counter
    mov %rsi, %r9          # r9 = n
    mov %rdx, %r12         # r12 = A
    mov %rcx, %r13         # r13 = B

    cmp $1, %r8
    jl .Ldone

    # number of interior elements = n - 2
    lea -2(%r9), %r14      # r14 = n-2 (count of interior elements), must be >=1 since n>=3

    movsd .Lthird(%rip), %xmm0   # xmm0 = 1/3 constant, broadcast later
    # build broadcast constant in xmm15 (scalar, we'll use vbroadcastsd for vector)

.Ltstep_loop:
    cmp $0, %r8
    jle .Ldone

    # ---- Step 1: B[i] = (A[i-1]+A[i]+A[i+1])/3  for i=1..n-2 ----
    mov $1, %r10            # r10 = current index i
    mov %r14, %r11          # r11 = remaining count = n-2

    vbroadcastsd .Lthird(%rip), %ymm8

.Lstep1_simd:
    cmp $4, %r11
    jl .Lstep1_scalar
    # load A[i-1..i+2], A[i..i+3], A[i+1..i+4]
    lea -8(%r12,%r10,8), %rax   # address of A[i-1]
    vmovupd (%rax), %ymm0        # A[i-1..i+2]
    vmovupd 8(%rax), %ymm1       # A[i..i+3]
    vmovupd 16(%rax), %ymm2      # A[i+1..i+4]
    vaddpd %ymm1, %ymm0, %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmulpd %ymm8, %ymm3, %ymm3
    lea (%r13,%r10,8), %rbx
    vmovupd %ymm3, (%rbx)
    add $4, %r10
    sub $4, %r11
    jmp .Lstep1_simd

.Lstep1_scalar:
    cmp $0, %r11
    jle .Lstep1_done
    movsd -8(%r12,%r10,8), %xmm0
    addsd (%r12,%r10,8), %xmm0
    addsd 8(%r12,%r10,8), %xmm0
    mulsd .Lthird(%rip), %xmm0
    movsd %xmm0, (%r13,%r10,8)
    inc %r10
    dec %r11
    jmp .Lstep1_scalar

.Lstep1_done:

    # ---- Step 2: A[i] = (B[i-1]+B[i]+B[i+1])/3  for i=1..n-2 ----
    mov $1, %r10
    mov %r14, %r11

.Lstep2_simd:
    cmp $4, %r11
    jl .Lstep2_scalar
    lea -8(%r13,%r10,8), %rax
    vmovupd (%rax), %ymm0
    vmovupd 8(%rax), %ymm1
    vmovupd 16(%rax), %ymm2
    vaddpd %ymm1, %ymm0, %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmulpd %ymm8, %ymm3, %ymm3
    lea (%r12,%r10,8), %rbx
    vmovupd %ymm3, (%rbx)
    add $4, %r10
    sub $4, %r11
    jmp .Lstep2_simd

.Lstep2_scalar:
    cmp $0, %r11
    jle .Lstep2_done
    movsd -8(%r13,%r10,8), %xmm0
    addsd (%r13,%r10,8), %xmm0
    addsd 8(%r13,%r10,8), %xmm0
    mulsd .Lthird(%rip), %xmm0
    movsd %xmm0, (%r12,%r10,8)
    inc %r10
    dec %r11
    jmp .Lstep2_scalar

.Lstep2_done:
    dec %r8
    jmp .Ltstep_loop

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.align 8
.Lthird:
    .double 0.33333333333333331483
