# jacobi1d - 1D Jacobi stencil kernel.
#
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# For tsteps iterations:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for 1 <= i <= n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for 1 <= i <= n-2
# Elements 0 and n-1 of both arrays are left untouched.
#
# GNU assembler (GAS), AT&T syntax, System V AMD64 ABI.
# Uses AVX/AVX2 (no AVX-512), no external calls.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
    .p2align 4
jacobi1d:
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    # All registers used below are caller-saved, so no spills are needed.

    # %ymm8 = broadcast of 1.0/3.0 (exact double constant)
    vbroadcastsd .Lthird(%rip), %ymm8

    lea     -2(%rsi), %r11          # r11 = n - 2  (number of interior elements)
    lea     -3(%r11), %r9           # r9  = n - 5  (exclusive vector-loop bound)
    lea     (%rdi, %rdi), %rax      # rax = 2*tsteps phases total
                                    # (each phase is one half of one iteration)

.Lphase:
    xor     %r8d, %r8d              # r8 = k, element offset (0-based);
                                    # dst[k+1] gets avg of src[k], src[k+1], src[k+2]

    # ---- vector loop: 4 doubles at a time (AVX2) ----
.Lvec_loop:
    cmp     %r9, %r8
    jge     .Ltail                  # need k <= n-6 so that src[k+5] is in range
    vmovupd (%rdx,%r8,8), %ymm0     # src[k .. k+3]
    vmovupd 8(%rdx,%r8,8), %ymm1    # src[k+1 .. k+4]
    vmovupd 16(%rdx,%r8,8), %ymm2   # src[k+2 .. k+5]
    vaddpd  %ymm1, %ymm0, %ymm0     # skill: (src[k+j] + src[k+j+1]) per lane
    vaddpd  %ymm2, %ymm0, %ymm0     #       + src[k+j+2]
    vdivpd  %ymm8, %ymm0, %ymm0     # IEEE divide by 3 (ulp-exact vs. scalar /3)
    vmovupd %ymm0, 8(%rcx,%r8,8)    # dst[k+1 .. k+4]
    add     $4, %r8
    cmp     %r9, %r8
    jl      .Lvec_loop

.Ltail:
    # ---- scalar loop: remaining 0..3 elements ----
    cmp     %r11, %r8
    jge     .Lnext_phase
.Lscalar_loop:
    vmovsd  (%rdx,%r8,8), %xmm0     # src[k]
    vmovsd  8(%rdx,%r8,8), %xmm1    # src[k+1]
    vmovsd  16(%rdx,%r8,8), %xmm2   # src[k+2]
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rcx,%r8,8)    # dst[k+1]
    inc     %r8
    cmp     %r11, %r8
    jl      .Lscalar_loop

.Lnext_phase:
    # Swap source and destination: B[i] pass reads A / writes B,
    # then A[i] pass reads B / writes A. Alternating keeps this correct
    # for every consecutive phase without extra registers.
    xchg    %rdx, %rcx
    dec     %rax
    jnz     .Lphase

    vzeroupper                      # avoid SSE/AVX transition penalty in caller
    ret

    # 1.0 / 3.0 rounded to nearest double (bit pattern 0x3fd5555555555555)
    .p2align 4
.Lthird:
    .quad 0x3fd5555555555555

    .size jacobi1d, .-jacobi1d
