    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
# void jacobi1d(long tsteps, long n, double *A, double *B)
#   %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
jacobi1d:
    test    %rdi, %rdi
    jle     .Lret0              # defensive: tsteps <= 0 -> nothing to do
    mov     %rsi, %r9
    sub     $2, %r9             # %r9  = M = n - 2 (interior count)
    jle     .Lret0              # defensive: n <= 2 -> no interior elements
    mov     %r9, %r10
    shl     $3, %r10            # %r10 = T = 8*M (end byte displacement)
    mov     %r9, %rax
    and     $-4, %rax           # V = M rounded down to a multiple of 4
    shl     $3, %rax
    mov     %rax, %r11          # %r11 = P = 8*V = 32*floor(M/4)
    vmovapd .LC3(%rip), %ymm3   # four copies of 3.0

.Lsteps:                        # outer loop: one full timestep per iteration
    # ---- Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3, i = 1..n-2 ----
    xor     %r8d, %r8d          # p = 0 (byte displacement, i = p/8 + 1)
.Lbvec:
    cmp     %r11, %r8
    jae     .Lbtail             # p >= P -> vector part done
    vmovupd (%rdx,%r8), %ymm0   # left   = A[k..k+3]
    vmovupd 8(%rdx,%r8), %ymm1  # center = A[k+1..k+4]
    vmovupd 16(%rdx,%r8), %ymm2 # right  = A[k+2..k+5]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rcx,%r8)  # B[k+1..k+4]
    add     $32, %r8
    jmp     .Lbvec
.Lbtail:
    cmp     %r10, %r8
    jae     .Lbdone             # p >= T -> pass done
.Lbtail_loop:
    vmovsd  (%rdx,%r8), %xmm0
    vmovsd  8(%rdx,%r8), %xmm1
    vmovsd  16(%rdx,%r8), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rcx,%r8)
    add     $8, %r8
    cmp     %r10, %r8
    jb      .Lbtail_loop
.Lbdone:
    # ---- Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, i = 1..n-2 ----
    xor     %r8d, %r8d
.Lavec:
    cmp     %r11, %r8
    jae     .Latail
    vmovupd (%rcx,%r8), %ymm0
    vmovupd 8(%rcx,%r8), %ymm1
    vmovupd 16(%rcx,%r8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rdx,%r8)  # A[k+1..k+4]
    add     $32, %r8
    jmp     .Lavec
.Latail:
    cmp     %r10, %r8
    jae     .Ladone
.Latail_loop:
    vmovsd  (%rcx,%r8), %xmm0
    vmovsd  8(%rcx,%r8), %xmm1
    vmovsd  16(%rcx,%r8), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rdx,%r8)
    add     $8, %r8
    cmp     %r10, %r8
    jb      .Latail_loop
.Ladone:
    dec     %rdi                # one full B/A pair finished
    jnz     .Lsteps
    vzeroupper
    ret
.Lret0:
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .p2align 5
.LC3:
    .double 3.0
    .double 3.0
    .double 3.0
    .double 3.0

    .section .note.GNU-stack,"",@progbits
