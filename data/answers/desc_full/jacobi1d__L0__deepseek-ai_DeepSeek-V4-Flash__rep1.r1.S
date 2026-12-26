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

    # Main time loop
    xorl    %ebx, %ebx          # t = 0
.Ltime_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    # ---------- First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ----------
    movq    $1, %rcx            # i = 1
    
    # Check if we have at least 5 elements to vectorize (need i+3 <= n-2)
    leaq    -5(%r13), %rax      # max vector start index
    cmpq    $1, %rax
    jl      .Lfirst_scalar      # if no room for vector, go scalar

.Lfirst_vec_loop:
    cmpq    %rax, %rcx
    jg      .Lfirst_postvec

    # Load A[i-1], A[i], A[i+1] for 4 elements at once
    leaq    -1(%r14,%rcx,8), %r8   # &A[i-1]
    leaq    (%r14,%rcx,8), %r9     # &A[i]
    leaq    1(%r14,%rcx,8), %r10   # &A[i+1]

    vmovupd (%r8), %ymm0       # A[i-1..i+2]
    vmovupd (%r9), %ymm1       # A[i..i+3]
    vmovupd (%r10), %ymm2      # A[i+1..i+4]

    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3   # sum = A[i-1]+A[i]+A[i+1] for 4 lanes

    vmulpd  .Lone_third(%rip), %ymm3, %ymm3   # multiply by 1/3

    leaq    (%r15,%rcx,8), %r11   # &B[i]
    vmovupd %ymm3, (%r11)

    addq    $4, %rcx
    jmp     .Lfirst_vec_loop

.Lfirst_postvec:
    # scalar remainder
.Lfirst_scalar:
    leaq    -1(%r13), %rdx      # n-1
    cmpq    %rdx, %rcx
    jge     .Lfirst_done        # if i >= n-1 stop

    # B[i] = (A[i-1]+A[i]+A[i+1])/3.0
    leaq    -1(%r14,%rcx,8), %r8
    movsd   (%r8), %xmm0
    leaq    (%r14,%rcx,8), %r9
    addsd   (%r9), %xmm0
    leaq    1(%r14,%rcx,8), %r10
    addsd   (%r10), %xmm0
    mulsd   .Lone_third(%rip), %xmm0
    leaq    (%r15,%rcx,8), %r11
    movsd   %xmm0, (%r11)

    incq    %rcx
    jmp     .Lfirst_scalar

.Lfirst_done:

    # ---------- Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ----------
    movq    $1, %rcx            # i = 1
    
    # Check for vectorization
    leaq    -5(%r13), %rax
    cmpq    $1, %rax
    jl      .Lsecond_scalar

.Lsecond_vec_loop:
    cmpq    %rax, %rcx
    jg      .Lsecond_postvec

    leaq    -1(%r15,%rcx,8), %r8   # &B[i-1]
    leaq    (%r15,%rcx,8), %r9     # &B[i]
    leaq    1(%r15,%rcx,8), %r10   # &B[i+1]

    vmovupd (%r8), %ymm0
    vmovupd (%r9), %ymm1
    vmovupd (%r10), %ymm2

    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3

    vmulpd  .Lone_third(%rip), %ymm3, %ymm3

    leaq    (%r14,%rcx,8), %r11
    vmovupd %ymm3, (%r11)

    addq    $4, %rcx
    jmp     .Lsecond_vec_loop

.Lsecond_postvec:
.Lsecond_scalar:
    leaq    -1(%r13), %rdx      # n-1
    cmpq    %rdx, %rcx
    jge     .Lsecond_done

    leaq    -1(%r15,%rcx,8), %r8
    movsd   (%r8), %xmm0
    leaq    (%r15,%rcx,8), %r9
    addsd   (%r9), %xmm0
    leaq    1(%r15,%rcx,8), %r10
    addsd   (%r10), %xmm0
    mulsd   .Lone_third(%rip), %xmm0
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
.Lone_third:
    .double 0.33333333333333333333333333333333

    .size   jacobi1d, .-jacobi1d
