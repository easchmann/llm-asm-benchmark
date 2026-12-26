.section .rodata
.align 32
one_third:
    .double 0.33333333333333333333333333333333

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Load constant 1/3 into xmm0 and broadcast to ymm0
    vmovsd  xmm0, one_third(%rip)
    vbroadcastsd ymm0, xmm0

    # Compute loop parameters
    # r8 = interior_count = n - 2
    mov     r8, rsi
    sub     r8, 2

    # r9 = vector_iters = interior_count / 4
    mov     r9, r8
    shr     r9, 2

    # r10 = remainder = interior_count % 4
    mov     r10, r8
    and     r10, 3

    # Check tsteps (rdi)
    test    rdi, rdi
    jz      .Lend

.Louter_loop:
    # ---------------------------------------------------------
    # Step 1: B from A  (src = A in rdx, dst = B in rcx)
    # ---------------------------------------------------------
    lea     r11, [rdx + 8]    # r11 = &A[1]
    lea     rsi, [rcx + 8]    # rsi = &B[1]

    # Vector loop for step 1
    mov     rax, r9
    test    rax, rax
    jz      .Lscalar_step1
.Lvector_step1:
    vmovupd ymm1, [r11 - 8]   # A[i-1 .. i+2]
    vmovupd ymm2, [r11]       # A[i   .. i+3]
    vmovupd ymm3, [r11 + 8]   # A[i+1 .. i+4]
    vaddpd  ymm1, ymm2
    vaddpd  ymm1, ymm3
    vmulpd  ymm1, ymm0
    vmovupd [rsi], ymm1
    add     r11, 32
    add     rsi, 32
    dec     rax
    jnz     .Lvector_step1

    # Scalar remainder loop for step 1
.Lscalar_step1:
    mov     rax, r10
    test    rax, rax
    jz      .Lstep1_done
.Lscalar_loop_step1:
    vmovsd  xmm1, [r11 - 8]
    vaddsd  xmm1, [r11]
    vaddsd  xmm1, [r11 + 8]
    vmulsd  xmm1, xmm0
    vmovsd  [rsi], xmm1
    add     r11, 8
    add     rsi, 8
    dec     rax
    jnz     .Lscalar_loop_step1
.Lstep1_done:

    # ---------------------------------------------------------
    # Step 2: A from B  (src = B in rcx, dst = A in rdx)
    # ---------------------------------------------------------
    lea     r11, [rcx + 8]    # r11 = &B[1]
    lea     rsi, [rdx + 8]    # rsi = &A[1]

    # Vector loop for step 2
    mov     rax, r9
    test    rax, rax
    jz      .Lscalar_step2
.Lvector_step2:
    vmovupd ymm1, [r11 - 8]   # B[i-1 .. i+2]
    vmovupd ymm2, [r11]       # B[i   .. i+3]
    vmovupd ymm3, [r11 + 8]   # B[i+1 .. i+4]
    vaddpd  ymm1, ymm2
    vaddpd  ymm1, ymm3
    vmulpd  ymm1, ymm0
    vmovupd [rsi], ymm1
    add     r11, 32
    add     rsi, 32
    dec     rax
    jnz     .Lvector_step2

    # Scalar remainder loop for step 2
.Lscalar_step2:
    mov     rax, r10
    test    rax, rax
    jz      .Lstep2_done
.Lscalar_loop_step2:
    vmovsd  xmm1, [r11 - 8]
    vaddsd  xmm1, [r11]
    vaddsd  xmm1, [r11 + 8]
    vmulsd  xmm1, xmm0
    vmovsd  [rsi], xmm1
    add     r11, 8
    add     rsi, 8
    dec     rax
    jnz     .Lscalar_loop_step2
.Lstep2_done:

    # Next outer iteration
    dec     rdi
    jnz     .Louter_loop

.Lend:
    ret

.size jacobi1d, .-jacobi1d
