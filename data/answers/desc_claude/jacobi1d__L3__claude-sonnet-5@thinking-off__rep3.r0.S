# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# For each timestep:
#   for i in 1..n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
#   for i in 1..n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
#
# Interior count = n-2. If n-2 <= 0, nothing to do.

.globl jacobi1d
.type jacobi1d,@function

jacobi1d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov     %rdi, %r8          # r8 = tsteps
    mov     %rsi, %r9          # r9 = n

    cmp     $3, %r9
    jl      .Ldone

    mov     %rdx, %r12         # r12 = A
    mov     %rcx, %r13         # r13 = B

    # interior count
    lea     -2(%r9), %r14      # r14 = n-2
    cmp     $1, %r14
    jl      .Ldone

    test    %r8, %r8
    jle     .Ldone

    vmovsd  .Lthird(%rip), %xmm15   # const 1/3
    vbroadcastsd .Lthird(%rip), %ymm14

    mov     %r8, %r15          # r15 = tsteps counter

.Ltstep_loop:
    # ---- Pass 1: B[i] = (A[i-1]+A[i]+A[i+1])/3, i=1..n-2 ----
    mov     $1, %rax           # rax = i
    mov     %r14, %rbx         # rbx = count of interior elems (n-2)
    # We'll process indices i=1 .. n-2 inclusive, i.e. r14 elements.
    # Vectorized: process 4 doubles at a time via AVX when possible.

    mov     $1, %rcx           # i = 1
.Lpass1_scalar_check:
    mov     %r14, %rdx         # total interior elements
    # number of remaining elements from i to n-2 inclusive = (n-2) - i + 1 = n-1-i
    mov     %r9, %rsi
    dec     %rsi
    sub     %rcx, %rsi         # rsi = n-1-i = remaining count
    cmp     $4, %rsi
    jl      .Lpass1_scalar

.Lpass1_vec_loop:
    # load A[i-1..i+2] region: need A[i-1], A[i], A[i+1] for 4 consecutive i's
    # left = A[i-1 .. i+2], mid = A[i .. i+3], right = A[i+1 .. i+4]
    lea     -8(%r12,%rcx,8), %rdi   # address of A[i-1]
    vmovupd (%rdi), %ymm0            # A[i-1],A[i],A[i+1],A[i+2]
    vmovupd 8(%rdi), %ymm1           # A[i],A[i+1],A[i+2],A[i+3]
    vmovupd 16(%rdi), %ymm2          # A[i+1],A[i+2],A[i+3],A[i+4]
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm3
    lea     (%r13,%rcx,8), %rsi
    vmovupd %ymm3, (%rsi)

    add     $4, %rcx
    mov     %r9, %rsi
    dec     %rsi
    sub     %rcx, %rsi
    cmp     $4, %rsi
    jge     .Lpass1_vec_loop

.Lpass1_scalar:
    # remaining scalar loop: i from rcx to n-2 inclusive
    mov     %r9, %rdx
    dec     %rdx                # rdx = n-1 (exclusive upper bound, i < n-1)
.Lpass1_scalar_loop:
    cmp     %rdx, %rcx
    jge     .Lpass2_init

    mov     %rcx, %rax
    dec     %rax
    vmovsd  (%r12,%rax,8), %xmm0   # A[i-1]
    vmovsd  (%r12,%rcx,8), %xmm1   # A[i]
    vaddsd  %xmm1, %xmm0, %xmm0
    lea     1(%rcx), %rax
    vmovsd  (%r12,%rax,8), %xmm1   # A[i+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rcx,8)

    inc     %rcx
    jmp     .Lpass1_scalar_loop

.Lpass2_init:
    # ---- Pass 2: A[i] = (B[i-1]+B[i]+B[i+1])/3, i=1..n-2 ----
    mov     $1, %rcx           # i = 1

.Lpass2_vec_check:
    mov     %r9, %rsi
    dec     %rsi
    sub     %rcx, %rsi         # remaining count
    cmp     $4, %rsi
    jl      .Lpass2_scalar

.Lpass2_vec_loop:
    lea     -8(%r13,%rcx,8), %rdi
    vmovupd (%rdi), %ymm0
    vmovupd 8(%rdi), %ymm1
    vmovupd 16(%rdi), %ymm2
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm3
    lea     (%r12,%rcx,8), %rsi
    vmovupd %ymm3, (%rsi)

    add     $4, %rcx
    mov     %r9, %rsi
    dec     %rsi
    sub     %rcx, %rsi
    cmp     $4, %rsi
    jge     .Lpass2_vec_loop

.Lpass2_scalar:
    mov     %r9, %rdx
    dec     %rdx
.Lpass2_scalar_loop:
    cmp     %rdx, %rcx
    jge     .Ltstep_end

    mov     %rcx, %rax
    dec     %rax
    vmovsd  (%r13,%rax,8), %xmm0
    vmovsd  (%r13,%rcx,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    lea     1(%rcx), %rax
    vmovsd  (%r13,%rax,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%rcx,8)

    inc     %rcx
    jmp     .Lpass2_scalar_loop

.Ltstep_end:
    dec     %r15
    jnz     .Ltstep_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.section .rodata
.align 8
.Lthird:
    .quad 0x3FD5555555555555   # 1.0/3.0
