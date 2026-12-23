# ----------------------------------------------------------------------------
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# Per time step:
#   phase 1: B[i] = (A[i-1]+A[i]+A[i+1]) / 3   for i = 1 .. n-2
#   phase 2: A[i] = (B[i-1]+B[i]+B[i+1]) / 3   for i = 1 .. n-2
#
# Elements 0 and n-1 (boundary values) of A and B are never written.
# Main loop is AVX (4 doubles/iteration) with a scalar tail; all loads
# and stores are unaligned (vmovupd / vmovsd), so no alignment
# assumptions are made.  n >= 3 and tsteps >= 1 hold at runtime.
#
# NOTE: the vector constant ({3,3,3,3}) lives in ymm8 and the scalar
# constant (3.0) lives in xmm9 -- they are separate registers so that
# loading the scalar value cannot clobber the upper lanes of ymm8.
# ----------------------------------------------------------------------------
    .text
    .globl jacobi1d
    .type  jacobi1d, @function
    .p2align 4
jacobi1d:
    push    %rbx                    # callee-saved registers used:
    push    %r12                    #   r12 = index i, rbx = B,
    push    %r13                    #   r13 = A, r14 = n,
    push    %r14                    #   r15 = time-step counter
    push    %r15

    mov     %rdi, %r15              # r15 = tsteps (loop counter)
    mov     %rsi, %r14              # r14 = n
    mov     %rdx, %r13              # r13 = A
    mov     %rcx, %rbx              # rbx = B

    vmovapd .LCvec3(%rip), %ymm8    # ymm8 = {3.0, 3.0, 3.0, 3.0}
    movsd   .LCscal3(%rip), %xmm9   # xmm9 = 3.0 (scalar tail loop)

.Ltime_loop:
    # ---------------- Phase 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 ------------
    lea     -4(%r14), %rax          # rax = n-4 : vector limit base
    lea     -2(%r14), %r11          # r11 = n-2 : scalar limit
    mov     $1, %r12                # i = 1
    cmp     %rax, %r12
    jge     .Lp1_scalar             # i=1 >= n-4 -> no vector iteration
.Lp1_vec:
    lea     -8(%r13,%r12,8), %rdx   # rdx = &A[i-1]
    vmovupd (%rdx),  %ymm0          # A[i-1 .. i+2]
    vmovupd 8(%rdx), %ymm1          # A[i   .. i+3]
    vmovupd 16(%rdx),%ymm2          # A[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm8, %ymm0, %ymm0     # /3
    lea     (%rbx,%r12,8), %r10     # &B[i]
    vmovupd %ymm0, (%r10)           # B[i..i+3]
    add     $4, %r12
    cmp     %rax, %r12
    jl      .Lp1_vec                # while i < n-4
.Lp1_scalar:
    cmp     %r11, %r12
    jg      .Lp2_begin
.Lp1_scal_loop:
    lea     -8(%r13,%r12,8), %rdx   # &A[i-1]
    vmovsd  (%rdx),  %xmm0          # A[i-1]
    vmovsd  8(%rdx), %xmm1          # A[i]
    vmovsd  16(%rdx),%xmm2          # A[i+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm9, %xmm0, %xmm0     # /3
    lea     (%rbx,%r12,8), %r10     # &B[i]
    vmovsd  %xmm0, (%r10)
    inc     %r12
    cmp     %r11, %r12
    jle     .Lp1_scal_loop

    # ---------------- Phase 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 -------------
.Lp2_begin:
    mov     $1, %r12                # i = 1  (rax = n-4, r11 = n-2 intact)
    cmp     %rax, %r12
    jge     .Lp2_scalar
.Lp2_vec:
    lea     -8(%rbx,%r12,8), %rdx   # rdx = &B[i-1]
    vmovupd (%rdx),  %ymm0          # B[i-1 .. i+2]
    vmovupd 8(%rdx), %ymm1          # B[i   .. i+3]
    vmovupd 16(%rdx),%ymm2          # B[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm8, %ymm0, %ymm0     # /3
    lea     (%r13,%r12,8), %r10     # &A[i]
    vmovupd %ymm0, (%r10)           # A[i..i+3]
    add     $4, %r12
    cmp     %rax, %r12
    jl      .Lp2_vec
.Lp2_scalar:
    cmp     %r11, %r12
    jg      .Lnext_step
.Lp2_scal_loop:
    lea     -8(%rbx,%r12,8), %rdx   # &B[i-1]
    vmovsd  (%rdx),  %xmm0          # B[i-1]
    vmovsd  8(%rdx), %xmm1          # B[i]
    vmovsd  16(%rdx),%xmm2          # B[i+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm9, %xmm0, %xmm0     # /3
    lea     (%r13,%r12,8), %r10     # &A[i]
    vmovsd  %xmm0, (%r10)
    inc     %r12
    cmp     %r11, %r12
    jle     .Lp2_scal_loop

.Lnext_step:
    dec     %r15
    jnz     .Ltime_loop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size jacobi1d, .-jacobi1d

# ----------------------------------------------------------------------------
# Read-only constants
# ----------------------------------------------------------------------------
    .section .rodata
    .align 32
.LCvec3:
    .double 3.0, 3.0, 3.0, 3.0      # for vdivpd (AVX vector divide)
.LCscal3:
    .double 3.0                     # scalar 3.0 for the vdivsd tail loop
