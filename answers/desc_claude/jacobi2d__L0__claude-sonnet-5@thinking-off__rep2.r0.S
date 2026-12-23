# void jacobi2d(long tsteps, long n, double *A, double *B)
# AT&T syntax, x86-64 SysV ABI
#
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Implements:
# for t in 0..tsteps:
#   for i in 1..n-2:
#     for j in 1..n-2:
#       B[i*n+j] = 0.2*(A[i*n+j]+A[i*n+j-1]+A[i*n+j+1]+A[(i+1)*n+j]+A[(i-1)*n+j])
#   for i in 1..n-2:
#     for j in 1..n-2:
#       A[i*n+j] = 0.2*(B[i*n+j]+B[i*n+j-1]+B[i*n+j+1]+B[(i+1)*n+j]+B[(i-1)*n+j])

    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    # Save args
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    # Check n >= 3 and tsteps >= 1 implicitly guaranteed by caller.
    movq %rdi, %r15        # r15 = tsteps
    movq %rsi, %r14        # r14 = n
    movq %rdx, %r12        # r12 = A
    movq %rcx, %r13        # r13 = B

    # n - 2 must be > 0 (n>=3 guaranteed), else nothing to do.
    leaq -2(%r14), %rbx    # rbx = n - 2  (number of interior rows/cols)
    cmpq $1, %rbx
    jl .Ldone

    movq $0.2, %rax        # dummy, replaced below with proper const load
.Lstart_loop:
    # load 0.2 constant into xmm15 (broadcast) for use throughout
    # We'll do this once before the time loop.
    jmp .Lsetup

.Lsetup:
    # Build constant 0.2 as double and broadcast to xmm15 (128-bit, used with mulpd)
    # Use a local constant via movabsq of bit pattern of 0.2 double
    movabsq $0x3FC999999999999A, %rax
    movq %rax, %xmm0
    movddup %xmm0, %xmm15     # xmm15 = [0.2, 0.2]
    vbroadcastsd %xmm0, %ymm14 # ymm14 = [0.2 x4] for AVX path

    xorq %rbp, %rbp          # rbp = t counter

.Ltime_loop:
    cmpq %r15, %rbp
    jge .Ldone

    # ---- Phase 1: B = f(A) ----
    movq $1, %r8              # i = 1
.Lphase1_i:
    movq %r14, %r9
    subq $1, %r9               # r9 = n-1
    cmpq %r9, %r8
    jge .Lphase1_i_done

    # compute row base offsets: i*n, (i-1)*n, (i+1)*n  (in elements)
    movq %r8, %r10
    imulq %r14, %r10            # r10 = i*n
    movq %r10, %r11
    subq %r14, %r11              # r11 = (i-1)*n
    movq %r10, %rsi
    addq %r14, %rsi               # rsi = (i+1)*n

    movq $1, %rcx                 # j = 1
    movq %r14, %rdx
    subq $1, %rdx                 # rdx = n-1 (exclusive bound)

    # AVX2 vectorized inner loop, process 4 doubles at a time
.Lphase1_j_vec:
    movq %rdx, %rax
    subq %rcx, %rax               # remaining = (n-1) - j
    cmpq $4, %rax
    jl .Lphase1_j_scalar

    # addresses: A + (r10+j)*8, etc.
    leaq (%r10,%rcx), %r9d_unused  # placeholder not used
    movq %r10, %r9
    addq %rcx, %r9                 # r9 = i*n + j
    leaq (%r12,%r9,8), %rax         # rax = &A[i*n+j]

    vmovupd (%rax), %ymm0           # center
    vmovupd -8(%rax), %ymm1         # left  (j-1)
    vmovupd 8(%rax), %ymm2          # right (j+1)

    movq %r11, %r9
    addq %rcx, %r9
    leaq (%r12,%r9,8), %r9           # &A[(i-1)*n+j]
    vmovupd (%r9), %ymm3

    movq %rsi, %r9
    addq %rcx, %r9
    leaq (%r12,%r9,8), %r9           # &A[(i+1)*n+j]
    vmovupd (%r9), %ymm4

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm14, %ymm0, %ymm0

    movq %r10, %r9
    addq %rcx, %r9
    leaq (%r13,%r9,8), %r9           # &B[i*n+j]
    vmovupd %ymm0, (%r9)

    addq $4, %rcx
    jmp .Lphase1_j_vec

.Lphase1_j_scalar:
    cmpq %rdx, %rcx
    jge .Lphase1_j_done

    movq %r10, %r9
    addq %rcx, %r9
    leaq (%r12,%r9,8), %rax          # &A[i*n+j]
    movsd (%rax), %xmm0
    movsd -8(%rax), %xmm1
    movsd 8(%rax), %xmm2

    movq %r11, %r9
    addq %rcx, %r9
    leaq (%r12,%r9,8), %r9
    movsd (%r9), %xmm3

    movq %rsi, %r9
    addq %rcx, %r9
    leaq (%r12,%r9,8), %r9
    movsd (%r9), %xmm4

    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    mulsd %xmm15, %xmm0

    movq %r10, %r9
    addq %rcx, %r9
    leaq (%r13,%r9,8), %r9
    movsd %xmm0, (%r9)

    incq %rcx
    jmp .Lphase1_j_scalar

.Lphase1_j_done:
    incq %r8
    jmp .Lphase1_i

.Lphase1_i_done:

    # ---- Phase 2: A = f(B) ----
    movq $1, %r8
.Lphase2_i:
    movq %r14, %r9
    subq $1, %r9
    cmpq %r9, %r8
    jge .Lphase2_i_done

    movq %r8, %r10
    imulq %r14, %r10
    movq %r10, %r11
    subq %r14, %r11
    movq %r10, %rsi
    addq %r14, %rsi

    movq $1, %rcx
    movq %r14, %rdx
    subq $1, %rdx

.Lphase2_j_vec:
    movq %rdx, %rax
    subq %rcx, %rax
    cmpq $4, %rax
    jl .Lphase2_j_scalar

    movq %r10, %r9
    addq %rcx, %r9
    leaq (%r13,%r9,8), %rax

    vmovupd (%rax), %ymm0
    vmovupd -8(%rax), %ymm1
    vmovupd 8(%rax), %ymm2

    movq %r11, %r9
    addq %rcx, %r9
    leaq (%r13,%r9,8), %r9
    vmovupd (%r9), %ymm3

    movq %rsi, %r9
    addq %rcx, %r9
    leaq (%r13,%r9,8), %r9
    vmovupd (%r9), %ymm4

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm14, %ymm0, %ymm0

    movq %r10, %r9
    addq %rcx, %r9
    leaq (%r12,%r9,8), %r9
    vmovupd %ymm0, (%r9)

    addq $4, %rcx
    jmp .Lphase2_j_vec

.Lphase2_j_scalar:
    cmpq %rdx, %rcx
    jge .Lphase2_j_done

    movq %r10, %r9
    addq %rcx, %r9
    leaq (%r13,%r9,8), %rax
    movsd (%rax), %xmm0
    movsd -8(%rax), %xmm1
    movsd 8(%rax), %xmm2

    movq %r11, %r9
    addq %rcx, %r9
    leaq (%r13,%r9,8), %r9
    movsd (%r9), %xmm3

    movq %rsi, %r9
    addq %rcx, %r9
    leaq (%r13,%r9,8), %r9
    movsd (%r9), %xmm4

    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    mulsd %xmm15, %xmm0

    movq %r10, %r9
    addq %rcx, %r9
    leaq (%r12,%r9,8), %r9
    movsd %xmm0, (%r9)

    incq %rcx
    jmp .Lphase2_j_scalar

.Lphase2_j_done:
    incq %r8
    jmp .Lphase2_i

.Lphase2_i_done:

    incq %rbp
    jmp .Ltime_loop

.Ldone:
    vzeroupper
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size jacobi2d, .-jacobi2d
