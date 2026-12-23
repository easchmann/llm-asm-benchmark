    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # n_plus = n - 1  (upper limit for loop i < n-1 means i <= n-2)
    leaq    -1(%r13), %rax
    movq    %rax, -8(%rbp)      # local: nm1 = n-1

    # Main time loop
    movq    $0, %rbx            # t = 0
.Ltime_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    # ---------- First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ----------
    movq    $1, %rcx            # i = 1
    # scalar fallback for tail if n small or alignment issues
    cmpq    $3, %r13
    jle     .Lfirst_scalar

    # vector loop: process 4 elements at a time (AVX2)
    leaq    -4(%r13), %rax      # limit for vectorized: i <= n-4-? need n-1-4
    # We'll vectorize from i=1 to i = n-2 inclusive, step 4
    # Compute max i for vector start: we need i+3 <= n-2  => i <= n-5
    leaq    -5(%r13), %rax      # last start index for vector
    cmpq    $1, %rax
    jl      .Lfirst_scalar      # if no room for vector

    movq    $1, %rcx            # i = 1

.Lfirst_vec_loop:
    cmpq    %rax, %rcx
    jg      .Lfirst_postvec     # if i > max vector start, exit

    # Load A[i-1], A[i], A[i+1] for i, i+1, i+2, i+3
    # We'll load 4 doubles starting at A+i-1, A+i, A+i+1
    leaq    -1(%r14,%rcx,8), %r8   # &A[i-1]
    leaq    (%r14,%rcx,8), %r9     # &A[i]
    leaq    1(%r14,%rcx,8), %r10   # &A[i+1]

    vmovupd (%r8), %ymm0       # A[i-1..i+2]
    vmovupd (%r9), %ymm1       # A[i..i+3]
    vmovupd (%r10), %ymm2      # A[i+1..i+4]

    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3   # sum = A[i-1]+A[i]+A[i+1] for 4 lanes

    vdivpd  .Lthree(%rip), %ymm3, %ymm3   # divide by 3

    leaq    (%r15,%rcx,8), %r11   # &B[i]
    vmovupd %ymm3, (%r11)

    addq    $4, %rcx
    jmp     .Lfirst_vec_loop

.Lfirst_postvec:
    # scalar remainder
.Lfirst_scalar:
    cmpq    %r13, %rcx
    jge     .Lfirst_done        # i >= n => stop (we need i < n-1, so i <= n-2)
    leaq    -1(%r13), %rdx      # nm1 = n-1
    cmpq    %rdx, %rcx
    jge     .Lfirst_done        # if i >= n-1 skip

    # B[i] = (A[i-1]+A[i]+A[i+1])/3.0
    leaq    -1(%r14,%rcx,8), %r8   # &A[i-1]
    movsd   (%r8), %xmm0
    leaq    (%r14,%rcx,8), %r9
    addsd   (%r9), %xmm0
    leaq    1(%r14,%rcx,8), %r10
    addsd   (%r10), %xmm0
    divsd   .Lthree(%rip), %xmm0
    leaq    (%r15,%rcx,8), %r11
    movsd   %xmm0, (%r11)

    incq    %rcx
    jmp     .Lfirst_scalar

.Lfirst_done:

    # ---------- Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ----------
    movq    $1, %rcx            # i = 1
    # scalar fallback
    cmpq    $3, %r13
    jle     .Lsecond_scalar

    # vector loop
    leaq    -5(%r13), %rax
    cmpq    $1, %rax
    jl      .Lsecond_scalar

    movq    $1, %rcx

.Lsecond_vec_loop:
    cmpq    %rax, %rcx
    jg      .Lsecond_postvec

    leaq    -1(%r15,%rcx,8), %r8   # &B[i-1]
    leaq    (%r15,%rcx,8), %r9
    leaq    1(%r15,%rcx,8), %r10

    vmovupd (%r8), %ymm0
    vmovupd (%r9), %ymm1
    vmovupd (%r10), %ymm2

    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3

    vdivpd  .Lthree(%rip), %ymm3, %ymm3

    leaq    (%r14,%rcx,8), %r11
    vmovupd %ymm3, (%r11)

    addq    $4, %rcx
    jmp     .Lsecond_vec_loop

.Lsecond_postvec:
.Lsecond_scalar:
    cmpq    %r13, %rcx
    jge     .Lsecond_done
    leaq    -1(%r13), %rdx
    cmpq    %rdx, %rcx
    jge     .Lsecond_done

    leaq    -1(%r15,%rcx,8), %r8
    movsd   (%r8), %xmm0
    leaq    (%r15,%rcx,8), %r9
    addsd   (%r9), %xmm0
    leaq    1(%r15,%rcx,8), %r10
    addsd   (%r10), %xmm0
    divsd   .Lthree(%rip), %xmm0
    leaq    (%r14,%rcx,8), %r11
    movsd   %xmm0, (%r11)

    incq    %rcx
    jmp     .Lsecond_scalar

.Lsecond_done:

    # Increment t and loop
    incq    %rbx
    jmp     .Ltime_loop

.Ldone:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .size   jacobi1d, .-jacobi1d
