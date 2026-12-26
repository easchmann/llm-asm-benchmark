# jacobi1d.S — x86-64, GNU as, AT&T syntax, System V AMD64 ABI
#
# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Per time step:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3,   i = 1 .. n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3,   i = 1 .. n-2
# Elements 0 and n-1 of both arrays are never written.
#
# Strategy: one sweep code path parameterized by src (r10) / dst (r11).
# Each time step starts with src=A, dst=B; after a sweep the pointers are
# exchanged unless src==B, which marks the end of the time step.
# Register use is caller-saved only: rdx, rcx, rsi, rdi, r8-r11, rax,
# xmm/ymm0-4.  No stack frame, no calls.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    vbroadcastsd .LCthree(%rip), %ymm4  # ymm4 = 3.0 broadcast to all 4 lanes

.Ltime_loop:                            # executes rdi times (tsteps >= 1)
    movq    %rdx, %r10                  # r10 = src = A
    movq    %rcx, %r11                  # r11 = dst = B

.Lsweep_setup:                          # one sweep: dst[i] = (src[i-1]+src[i]+src[i+1])/3
    leaq    -2(%rsi), %r9               # m = n - 2 interior elements
    shrq    $2, %r9                     # full 4-wide groups = (n-2) >> 2
    movl    $1, %r8d                    # i = 1
    testq   %r9, %r9
    jz      .Ltail_setup                # fewer than 4 interior elements

.Lvec_loop:                             # 4 doubles per iteration
    vmovupd -8(%r10,%r8,8), %ymm0       # src[i-1 .. i+2]  (left neighbours)
    vmovupd (%r10,%r8,8), %ymm1         # src[i   .. i+3]  (center)
    vmovupd 8(%r10,%r8,8), %ymm2        # src[i+1 .. i+4]  (right neighbours)
    vaddpd  %ymm1, %ymm0, %ymm3         # left + center
    vaddpd  %ymm2, %ymm3, %ymm3         # (left + center) + right
    vdivpd  %ymm4, %ymm3, %ymm3         # / 3.0
    vmovupd %ymm3, (%r11,%r8,8)         # dst[i .. i+3]
    addq    $4, %r8
    decq    %r9
    jnz     .Lvec_loop

.Ltail_setup:
    leaq    -1(%rsi), %rax              # tail bound: loop while i < n-1 (i <= n-2)
.Ltail_loop:
    cmpq    %rax, %r8
    jge     .Lsweep_done
    vmovsd  -8(%r10,%r8,8), %xmm0       # src[i-1]
    vaddsd  (%r10,%r8,8), %xmm0, %xmm0  # + src[i]
    vaddsd  8(%r10,%r8,8), %xmm0, %xmm0 # + src[i+1]
    vdivsd  %xmm4, %xmm0, %xmm0         # / 3.0
    vmovsd  %xmm0, (%r11,%r8,8)         # dst[i]
    incq    %r8
    jmp     .Ltail_loop

.Lsweep_done:
    cmpq    %rcx, %r10                  # src == B means second sweep finished
    je      .Lstep_done
    xchgq   %r10, %r11                  # swap src/dst and run the second sweep
    jmp     .Lsweep_setup

.Lstep_done:
    decq    %rdi
    jnz     .Ltime_loop
    vzeroupper                          # clear AVX upper state before returning
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata.cst8,"aM",@progbits,8
    .align 8
.LCthree:
    .double 3.0
