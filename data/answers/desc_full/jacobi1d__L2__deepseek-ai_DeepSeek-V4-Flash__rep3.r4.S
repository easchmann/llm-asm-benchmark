    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

jacobi1d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                # align stack

    mov     %rdx, %r8               # A
    mov     %rcx, %r9               # B

    # n-2 interior count
    lea     -2(%rsi), %rax
    mov     %rax, %r10              # r10 = interior elements count

    # If interior count <= 0, done (should not happen for n>=3 but safe)
    test    %r10, %r10
    jle     .done

    # Compute vectorized loop parameters (process 8 doubles per iter)
    mov     %r10, %rax
    mov     $8, %rcx
    xor     %edx, %edx
    div     %rcx
    mov     %rax, %r11              # full vector iterations
    mov     %rdx, %r12              # remainder

    # If no full vectors, go to scalar main loop
    test    %r11, %r11
    jz      .scalar_main

    # Main tsteps loop
    .align 16
.Ltstep_loop:
    # Step 1: compute B from A
    mov     $0, %r13
    mov     %r11, %r14
.Lstep1_vector:
    vmovupd (%r8,%r13,8), %ymm0     # A[i-1]
    vmovupd 8(%r8,%r13,8), %ymm1    # A[i]
    vmovupd 16(%r8,%r13,8), %ymm2   # A[i+1]
    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  .Lone_third(%rip), %ymm3, %ymm3
    lea     1(%r13), %rax
    vmovupd %ymm3, (%r9,%rax,8)
    add     $8, %r13
    dec     %r14
    jnz     .Lstep1_vector

    # Scalar remainder for step 1
    test    %r12, %r12
    jz      .Lstep2_start
    mov     %r11, %r13
    imul    $8, %r13, %r13
    mov     %r12, %r15
.Lrem1:
    mov     %r13, %rax
    add     $1, %rax
    vmovsd  (%r8,%r13,8), %xmm0
    vaddsd  8(%r8,%r13,8), %xmm0, %xmm0
    vaddsd  16(%r8,%r13,8), %xmm0, %xmm0
    vdivsd  .Lthree(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)
    inc     %r13
    dec     %r15
    jnz     .Lrem1

.Lstep2_start:
    # Step 2: compute A from B
    mov     $0, %r13
    mov     %r11, %r14
.Lstep2_vector:
    vmovupd (%r9,%r13,8), %ymm0     # B[i-1]
    vmovupd 8(%r9,%r13,8), %ymm1    # B[i]
    vmovupd 16(%r9,%r13,8), %ymm2   # B[i+1]
    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  .Lone_third(%rip), %ymm3, %ymm3
    lea     1(%r13), %rax
    vmovupd %ymm3, (%r8,%rax,8)
    add     $8, %r13
    dec     %r14
    jnz     .Lstep2_vector

    # Scalar remainder for step 2
    test    %r12, %r12
    jz      .Lnext_tstep
    mov     %r11, %r13
    imul    $8, %r13, %r13
    mov     %r12, %r15
.Lrem2:
    mov     %r13, %rax
    add     $1, %rax
    vmovsd  (%r9,%r13,8), %xmm0
    vaddsd  8(%r9,%r13,8), %xmm0, %xmm0
    vaddsd  16(%r9,%r13,8), %xmm0, %xmm0
    vdivsd  .Lthree(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %r13
    dec     %r15
    jnz     .Lrem2

.Lnext_tstep:
    dec     %rdi
    jnz     .Ltstep_loop
    jmp     .done

.scalar_main:
    # All interior points handled scalar (n-2 < 8)
    mov     $0, %r13                # offset = 0
.Lscalar_all:
    # Step1 scalar
    mov     %r13, %rax
    add     $1, %rax
    vmovsd  (%r8,%r13,8), %xmm0
    vaddsd  8(%r8,%r13,8), %xmm0, %xmm0
    vaddsd  16(%r8,%r13,8), %xmm0, %xmm0
    vdivsd  .Lthree(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)

    # Step2 scalar
    mov     %r13, %rax
    add     $1, %rax
    vmovsd  (%r9,%r13,8), %xmm0
    vaddsd  8(%r9,%r13,8), %xmm0, %xmm0
    vaddsd  16(%r9,%r13,8), %xmm0, %xmm0
    vdivsd  .Lthree(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rax,8)

    inc     %r13
    cmp     %r10, %r13
    jl      .Lscalar_all

    dec     %rdi
    jnz     .scalar_main
    jmp     .done

.done:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lone_third:
    .double 0.33333333333333333333
.Lthree:
    .double 3.0
