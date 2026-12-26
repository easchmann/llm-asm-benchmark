.section .rodata
.align 32
.LC_inv3:
    .double 0.333333333333333314829616256247390992939472198486328125  # 1.0/3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
.align 16
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Compute n-2 once
    mov     %rsi, %r8
    sub     $2, %r8                 # %r8 = n-2 (inner loop trip count)
    mov     %r8, %r10
    shr     $2, %r10                # %r10 = vector iteration count (n-2)/4
    mov     %r8, %r11
    and     $3, %r11                # %r11 = remainder count (n-2)%4

    # Broadcast 1/3.0 to all lanes of ymm0
    vbroadcastsd .LC_inv3(%rip), %ymm0

.Louter_loop:
    # --- First kernel: B[i] = (A[i-1]+A[i]+A[i+1])/3 for i=1..n-2 ---
    xor     %r9, %r9                # %r9 = element index (0, 4, 8...)

    # Vectorized loop (unrolled 2x, processes 8 elements per iteration)
    mov     %r10, %rax
    shr     %rax                    # %rax = vector_count / 2
    jz      .Lvec1_single_check

.Lvec1_unrolled:
    # Iteration 1: indices %r9+1 .. %r9+4
    vmovupd (%rdx,%r9,8), %ymm1             # A[i-1]
    vmovupd 8(%rdx,%r9,8), %ymm2            # A[i]
    vmovupd 16(%rdx,%r9,8), %ymm3           # A[i+1]
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm4
    vmulpd  %ymm4, %ymm0, %ymm4
    vmovupd %ymm4, 8(%rcx,%r9,8)            # B[i]

    # Iteration 2: indices %r9+5 .. %r9+8
    vmovupd 32(%rdx,%r9,8), %ymm5           # A[i-1]
    vmovupd 40(%rdx,%r9,8), %ymm6           # A[i]
    vmovupd 48(%rdx,%r9,8), %ymm7           # A[i+1]
    vaddpd  %ymm5, %ymm6, %ymm8
    vaddpd  %ymm8, %ymm7, %ymm8
    vmulpd  %ymm8, %ymm0, %ymm8
    vmovupd %ymm8, 40(%rcx,%r9,8)           # B[i]

    add     $8, %r9
    dec     %rax
    jnz     .Lvec1_unrolled

.Lvec1_single_check:
    test    $1, %r10
    jz      .Lvec1_done
    # Single vector iteration (4 elements)
    vmovupd (%rdx,%r9,8), %ymm1
    vmovupd 8(%rdx,%r9,8), %ymm2
    vmovupd 16(%rdx,%r9,8), %ymm3
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm4
    vmulpd  %ymm4, %ymm0, %ymm4
    vmovupd %ymm4, 8(%rcx,%r9,8)
    add     $4, %r9
.Lvec1_done:

    # Scalar remainder loop for B
    test    %r11, %r11
    jz      .Lloop1_end
    mov     %r11, %rax
.Lscalar_loop1:
    vmovsd  (%rdx,%r9,8), %xmm1             # A[i-1]
    vmovsd  8(%rdx,%r9,8), %xmm2            # A[i]
    vmovsd  16(%rdx,%r9,8), %xmm3           # A[i+1]
    vaddsd  %xmm1, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm4
    vmulsd  %xmm4, %xmm0, %xmm4
    vmovsd  %xmm4, 8(%rcx,%r9,8)            # B[i]
    inc     %r9
    dec     %rax
    jnz     .Lscalar_loop1
.Lloop1_end:

    # --- Second kernel: A[i] = (B[i-1]+B[i]+B[i+1])/3 for i=1..n-2 ---
    xor     %r9, %r9                # reset index

    # Vectorized loop (unrolled 2x)
    mov     %r10, %rax
    shr     %rax
    jz      .Lvec2_single_check

.Lvec2_unrolled:
    # Iteration 1
    vmovupd (%rcx,%r9,8), %ymm1             # B[i-1]
    vmovupd 8(%rcx,%r9,8), %ymm2            # B[i]
    vmovupd 16(%rcx,%r9,8), %ymm3           # B[i+1]
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm4
    vmulpd  %ymm4, %ymm0, %ymm4
    vmovupd %ymm4, 8(%rdx,%r9,8)            # A[i]

    # Iteration 2
    vmovupd 32(%rcx,%r9,8), %ymm5           # B[i-1]
    vmovupd 40(%rcx,%r9,8), %ymm6           # B[i]
    vmovupd 48(%rcx,%r9,8), %ymm7           # B[i+1]
    vaddpd  %ymm5, %ymm6, %ymm8
    vaddpd  %ymm8, %ymm7, %ymm8
    vmulpd  %ymm8, %ymm0, %ymm8
    vmovupd %ymm8, 40(%rdx,%r9,8)           # A[i]

    add     $8, %r9
    dec     %rax
    jnz     .Lvec2_unrolled

.Lvec2_single_check:
    test    $1, %r10
    jz      .Lvec2_done
    vmovupd (%rcx,%r9,8), %ymm1
    vmovupd 8(%rcx,%r9,8), %ymm2
    vmovupd 16(%rcx,%r9,8), %ymm3
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm4
    vmulpd  %ymm4, %ymm0, %ymm4
    vmovupd %ymm4, 8(%rdx,%r9,8)
    add     $4, %r9
.Lvec2_done:

    # Scalar remainder loop for A
    test    %r11, %r11
    jz      .Lloop2_end
    mov     %r11, %rax
.Lscalar_loop2:
    vmovsd  (%rcx,%r9,8), %xmm1             # B[i-1]
    vmovsd  8(%rcx,%r9,8), %xmm2            # B[i]
    vmovsd  16(%rcx,%r9,8), %xmm3           # B[i+1]
    vaddsd  %xmm1, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm4
    vmulsd  %xmm4, %xmm0, %xmm4
    vmovsd  %xmm4, 8(%rdx,%r9,8)            # A[i]
    inc     %r9
    dec     %rax
    jnz     .Lscalar_loop2
.Lloop2_end:

    # Next time step
    dec     %rdi
    jnz     .Louter_loop

    ret

.size jacobi1d, .-jacobi1d
