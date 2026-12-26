    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps,  rsi = n,  rdx = A,  rcx = B
#
# Each time step:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i = 1 .. n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i = 1 .. n-2
# Elements 0 and n-1 of both arrays are never written.
# Uses AVX (4 doubles per iteration) with a scalar remainder loop.
# Only caller-saved registers are used, so no registers need saving.

jacobi1d:
    lea      -2(%rsi), %rsi                 # rsi = m = n - 2  (interior count)
    vbroadcastsd .LCthree(%rip), %ymm4      # ymm4 = [3.0, 3.0, 3.0, 3.0]
    lea      -3(%rsi), %r11                 # r11 = m - 3: max i for the vector loop

.Ltimestep:
    # ---------- B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ----------
    mov      $1, %r8                        # i = 1
    cmp      %r11, %r8
    jg       .Lb_scalar                     # fewer than 4 interior points left
.Lb_vector:
    vmovupd  -8(%rdx,%r8,8), %ymm0          # A[i-1 .. i+2]
    vmovupd   (%rdx,%r8,8), %ymm1           # A[i   .. i+3]
    vmovupd  8(%rdx,%r8,8), %ymm2           # A[i+1 .. i+4]
    vaddpd   %ymm1, %ymm0, %ymm0            # (A[i-1] + A[i])
    vaddpd   %ymm2, %ymm0, %ymm0            #             + A[i+1]
    vdivpd   %ymm4, %ymm0, %ymm0            #             / 3.0
    vmovupd  %ymm0, (%rcx,%r8,8)            # B[i .. i+3]
    add      $4, %r8
    cmp      %r11, %r8
    jle      .Lb_vector
.Lb_scalar:
    cmp      %rsi, %r8
    jg       .Lb_done                       # i > m: finished
    vmovsd   -8(%rdx,%r8,8), %xmm0          # A[i-1]
    vaddsd    (%rdx,%r8,8), %xmm0, %xmm0    # + A[i]
    vaddsd   8(%rdx,%r8,8), %xmm0, %xmm0    # + A[i+1]
    vdivsd   %xmm4, %xmm0, %xmm0            # / 3.0
    vmovsd   %xmm0, (%rcx,%r8,8)            # B[i]
    inc      %r8
    jmp      .Lb_scalar
.Lb_done:

    # ---------- A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ----------
    mov      $1, %r8                        # i = 1
    cmp      %r11, %r8
    jg       .La_scalar
.La_vector:
    vmovupd  -8(%rcx,%r8,8), %ymm0          # B[i-1 .. i+2]
    vmovupd   (%rcx,%r8,8), %ymm1           # B[i   .. i+3]
    vmovupd  8(%rcx,%r8,8), %ymm2           # B[i+1 .. i+4]
    vaddpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm2, %ymm0, %ymm0
    vdivpd   %ymm4, %ymm0, %ymm0
    vmovupd  %ymm0, (%rdx,%r8,8)            # A[i .. i+3]
    add      $4, %r8
    cmp      %r11, %r8
    jle      .La_vector
.La_scalar:
    cmp      %rsi, %r8
    jg       .La_done                       # i > m: finished
    vmovsd   -8(%rcx,%r8,8), %xmm0          # B[i-1]
    vaddsd    (%rcx,%r8,8), %xmm0, %xmm0    # + B[i]
    vaddsd   8(%rcx,%r8,8), %xmm0, %xmm0    # + B[i+1]
    vdivsd   %xmm4, %xmm0, %xmm0            # / 3.0
    vmovsd   %xmm0, (%rdx,%r8,8)            # A[i]
    inc      %r8
    jmp      .La_scalar
.La_done:

    dec      %rdi                           # --tsteps
    jnz      .Ltimestep

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.LCthree:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
