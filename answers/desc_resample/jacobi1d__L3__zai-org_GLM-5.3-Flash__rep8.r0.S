# jacobi1d - 1D Jacobi stencil kernel
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Per timestep:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i = 1 .. n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i = 1 .. n-2
#
# Uses AVX (4 doubles per iteration) with a scalar tail. No AVX-512,
# no calls, no caller state preserved beyond the ABI requirements.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

    .section .rodata
    .align 32
inv3:
    .quad   0x3fd5555555555555      # 1.0/3.0 (correctly rounded)
    .quad   0x3fd5555555555555
    .quad   0x3fd5555555555555
    .quad   0x3fd5555555555555

    .text
jacobi1d:
    # ---- compute loop bounds ------------------------------------------
    # r10 = n - 1  : exclusive end of the scalar loop (interior is 1..n-2)
    # r11 = ((n-2) & ~3) + 1 : exclusive end of the vector loop
    mov     r10, rsi
    sub     r10, 1

    mov     r11, rsi
    sub     r11, 2                  # m = number of interior elements
    and     r11, -4                 # round down to multiple of 4
    add     r11, 1                  # vector loop runs while i < r11

    # ---- constants ----------------------------------------------------
    vmovapd ymm15, [rip+inv3]       # four copies of 1/3 for vector path
    vmovsd  xmm14, [rip+inv3]       # scalar 1/3 for the tail

    # ---- time-stepping loop -------------------------------------------
.Ltime_loop:
    # ---------------- phase 1: B[i] = (A[i-1]+A[i]+A[i+1]) / 3 ----------
    mov     rax, 1
.Lvec_B:
    cmp     rax, r11
    jae     .Lscal_B
    vmovupd ymm0, [rdx + rax*8 - 8]     # A[i-1 .. i+2]
    vmovupd ymm1, [rdx + rax*8]         # A[i   .. i+3]
    vmovupd ymm2, [rdx + rax*8 + 8]     # A[i+1 .. i+4]
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vdivpd  ymm0, ymm0, ymm15
    vmovupd [rcx + rax*8], ymm0         # B[i .. i+3]
    add     rax, 4
    jmp     .Lvec_B
.Lscal_B:
    cmp     rax, r10
    jae     .Lphase2
    vmovsd  xmm0, [rdx + rax*8 - 8]     # A[i-1]
    vaddsd  xmm0, xmm0, [rdx + rax*8]   # + A[i]
    vaddsd  xmm0, xmm0, [rdx + rax*8 + 8] # + A[i+1]
    vdivsd  xmm0, xmm0, xmm14
    vmovsd  [rcx + rax*8], xmm0
    add     rax, 1
    jmp     .Lscal_B

    # ---------------- phase 2: A[i] = (B[i-1]+B[i]+B[i+1]) / 3 ----------
.Lphase2:
    mov     rax, 1
.Lvec_A:
    cmp     rax, r11
    jae     .Lscal_A
    vmovupd ymm0, [rcx + rax*8 - 8]     # B[i-1 .. i+2]
    vmovupd ymm1, [rcx + rax*8]         # B[i   .. i+3]
    vmovupd ymm2, [rcx + rax*8 + 8]     # B[i+1 .. i+4]
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vdivpd  ymm0, ymm0, ymm15
    vmovupd [rdx + rax*8], ymm0         # A[i .. i+3]
    add     rax, 4
    jmp     .Lvec_A
.Lscal_A:
    cmp     rax, r10
    jae     .Lnext_step
    vmovsd  xmm0, [rcx + rax*8 - 8]     # B[i-1]
    vaddsd  xmm0, xmm0, [rcx + rax*8]   # + B[i]
    vaddsd  xmm0, xmm0, [rcx + rax*8 + 8] # + B[i+1]
    vdivsd  xmm0, xmm0, xmm14
    vmovsd  [rdx + rax*8], xmm0
    add     rax, 1
    jmp     .Lscal_A

    # ---------------- next timestep -------------------------------------
.Lnext_step:
    sub     rdi, 1
    jne     .Ltime_loop

.Ldone:
    vzeroupper
    ret
    .size   jacobi1d, . - jacobi1d
