.section .rodata
.align 32
one_third:
    .double 0.33333333333333333333333333333333

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Load constant 1/3 into xmm0 and broadcast to ymm0
    vmovsd  one_third(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Compute loop parameters
    # r8 = interior_count = n - 2
    mov     %rsi, %r8
    sub     $2, %r8

    # r9 = vector_iters = interior_count / 4
    mov     %r8, %r9
    shr     $2, %r9

    # r10 = remainder = interior_count % 4
    mov     %r8, %r10
    and     $3, %r10

    # Check tsteps (rdi)
    test    %rdi, %rdi
    jz      .Lend

.Louter_loop:
    # ---------------------------------------------------------
    # Step 1: B from A  (src = A in rdx, dst = B in rcx)
    # ---------------------------------------------------------
    lea     8(%rdx), %r11    # r11 = &A[1]
    lea     8(%rcx), %rsi    # rsi = &B[1]

    # Vector loop for step 1
    mov     %r9, %rax
    test    %rax, %rax
    jz      .Lscalar_step1
.Lvector_step1:
    vmovupd -8(%r11), %ymm1   # A[i-1 .. i+2]
    vmovupd (%r11), %ymm2     # A[i   .. i+3]
    vmovupd 8(%r11), %ymm3    # A[i+1 .. i+4]
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    add     $32, %r11
    add     $32, %rsi
    dec     %rax
    jnz     .Lvector_step1

    # Scalar remainder loop for step 1
.Lscalar_step1:
    mov     %r10, %rax
    test    %rax, %rax
    jz      .Lstep1_done
.Lscalar_loop_step1:
    vmovsd  -8(%r11), %xmm1
    vaddsd  (%r11), %xmm1, %xmm1
    vaddsd  8(%r11), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    add     $8, %r11
    add     $8, %rsi
    dec     %rax
    jnz     .Lscalar_loop_step1
.Lstep1_done:

    # ---------------------------------------------------------
    # Step 2: A from B  (src = B in rcx, dst = A in rdx)
    # ---------------------------------------------------------
    lea     8(%rcx), %r11    # r11 = &B[1]
    lea     8(%rdx), %rsi    # rsi = &A[1]

    # Vector loop for step 2
    mov     %r9, %rax
    test    %rax, %rax
    jz      .Lscalar_step2
.Lvector_step2:
    vmovupd -8(%r11), %ymm1   # B[i-1 .. i+2]
    vmovupd (%r11), %ymm2     # B[i   .. i+3]
    vmovupd 8(%r11), %ymm3    # B[i+1 .. i+4]
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    add     $32, %r11
    add     $32, %rsi
    dec     %rax
    jnz     .Lvector_step2

    # Scalar remainder loop for step 2
.Lscalar_step2:
    mov     %r10, %rax
    test    %rax, %rax
    jz      .Lstep2_done
.Lscalar_loop_step2:
    vmovsd  -8(%r11), %xmm1
    vaddsd  (%r11), %xmm1, %xmm1
    vaddsd  8(%r11), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    add     $8, %r11
    add     $8, %rsi
    dec     %rax
    jnz     .Lscalar_loop_step2
.Lstep2_done:

    # Next outer iteration
    dec     %rdi
    jnz     .Louter_loop

.Lend:
    ret

.size jacobi1d, .-jacobi1d
