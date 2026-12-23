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

    # We will keep pointers:
    #   r8  = A
    #   r9  = B
    mov     %rdx, %r8               # A
    mov     %rcx, %r9               # B

    # n-2 is the interior count
    lea     -2(%rsi), %rax          # rax = n-2
    mov     %rax, %r10              # r10 = interior elements count

    # Check if interior count == 0? n>=3 so always >=1, but handle anyway
    test    %r10, %r10
    jle     .done

    # Compute vectorized loop parameters
    # We'll process 8 doubles per iteration (AVX2)
    mov     %r10, %rax              # count
    mov     $8, %rcx
    xor     %edx, %edx
    div     %rcx                    # rax = count / 8, rdx = count % 8
    mov     %rax, %r11              # r11 = full vector iterations (80-bit quotient)
    mov     %rdx, %r12              # r12 = remainder

    # If no full vectors, go to scalar path
    test    %r11, %r11
    jz      .scalar_main

    # Main tsteps loop
    .align 16
.Ltstep_loop:
    # Step 1: compute B for interior points
    mov     $0, %r13                # offset = 0
    mov     %r11, %r14              # vector iterations counter
.Lstep1_vector:
    # Load A[i-1], A[i], A[i+1] for 8 consecutive points
    vmovupd (%r8,%r13,8), %ymm0     # A[i-1]
    vmovupd 8(%r8,%r13,8), %ymm1    # A[i]
    vmovupd 16(%r8,%r13,8), %ymm2   # A[i+1]

    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  .Lone_third(%rip), %ymm3, %ymm3

    # Store to B[i], where i = offset+1
    lea     1(%r13), %rax
    vmovupd %ymm3, (%r9,%rax,8)

    add     $8, %r13
    dec     %r14
    jnz     .Lstep1_vector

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

    # Handle remainder (scalar) for this step
    test    %r12, %r12
    jz      .Lnext_tstep

    # Scalar remainder for step 1
    mov     %r11, %r13
    imul    $8, %r13, %r13          # start offset = full_vecs*8
    mov     %r12, %r15              # remainder count
.Lrem1:
    mov     %r13, %rax
    add     $1, %rax                # i = offset+1
    vmovsd  (%r8,%r13,8), %xmm0
    vaddsd  8(%r8,%r13,8), %xmm0, %xmm0
    vaddsd  16(%r8,%r13,8), %xmm0, %xmm0
    vdivsd  .Lthree(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)
    inc     %r13
    dec     %r15
    jnz     .Lrem1

    # Scalar remainder for step 2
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
    dec     %rdi                    # tsteps--
    jnz     .Ltstep_loop
    jmp     .done

.scalar_main:
    # All interior points handled scalar (count < 8)
    mov     $0, %r13                # offset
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

    .section .rodata
    .align 8
.Lone_third:
    .double 0.33333333333333333333
.Lthree:
    .double 3.0

    .size   jacobi1d, .-jacobi1d
