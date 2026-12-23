.section .rodata
.align 32
.LC0:
    .double 0.33333333333333331   # 1.0/3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Load constant 1/3 into %ymm0 (broadcast to all 4 lanes)
    vbroadcastsd .LC0(%rip), %ymm0

    # Parameters (System V AMD64):
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    # All are caller-saved, we can modify them.

.Louter:
    testq   %rdi, %rdi
    jz      .Ldone
    decq    %rdi

    # ---------- Update B from A ----------
    # Compute vector_count = (n-2)/4, scalar_count = (n-2)%4
    movq    %rsi, %r10
    subq    $2, %r10            # %r10 = n-2
    movq    %r10, %r11
    shrq    $2, %r10            # %r10 = vector_count
    andq    $3, %r11            # %r11 = scalar_count

    # Vector loop for B
    movq    %rdx, %r8           # %r8 = A base (source for A[i-1])
    leaq    8(%rcx), %r9        # %r9 = B+1 (destination for B[i])
    testq   %r10, %r10
    jz      .LB_scalar

.LB_vec:
    vmovupd (%r8), %ymm1        # A[i-1 .. i+2]
    vmovupd 8(%r8), %ymm2       # A[i   .. i+3]
    vmovupd 16(%r8), %ymm3      # A[i+1 .. i+4]
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4 # multiply by 1/3
    vmovupd %ymm4, (%r9)        # store to B[i .. i+3]
    addq    $32, %r8
    addq    $32, %r9
    decq    %r10
    jnz     .LB_vec

.LB_scalar:
    testq   %r11, %r11
    jz      .LB_done

.LB_sloop:
    vmovsd  (%r8), %xmm1
    vmovsd  8(%r8), %xmm2
    vmovsd  16(%r8), %xmm3
    vaddsd  %xmm1, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %r11
    jnz     .LB_sloop

.LB_done:

    # ---------- Update A from B ----------
    movq    %rsi, %r10
    subq    $2, %r10            # %r10 = n-2
    movq    %r10, %r11
    shrq    $2, %r10            # %r10 = vector_count
    andq    $3, %r11            # %r11 = scalar_count

    movq    %rcx, %r8           # %r8 = B base (source for B[i-1])
    leaq    8(%rdx), %r9        # %r9 = A+1 (destination for A[i])
    testq   %r10, %r10
    jz      .LA_scalar

.LA_vec:
    vmovupd (%r8), %ymm1
    vmovupd 8(%r8), %ymm2
    vmovupd 16(%r8), %ymm3
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%r9)
    addq    $32, %r8
    addq    $32, %r9
    decq    %r10
    jnz     .LA_vec

.LA_scalar:
    testq   %r11, %r11
    jz      .LA_done

.LA_sloop:
    vmovsd  (%r8), %xmm1
    vmovsd  8(%r8), %xmm2
    vmovsd  16(%r8), %xmm3
    vaddsd  %xmm1, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %r11
    jnz     .LA_sloop

.LA_done:

    jmp     .Louter

.Ldone:
    ret

.size jacobi1d, .-jacobi1d
