# ----------------------------------------------------------------------------
# jacobi1d(long tsteps, long n, double *A, double *B)
#
#   %rdi = tsteps   %rsi = n   %rdx = A   %rcx = B
#
# For each time step:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for 1 <= i <= n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for 1 <= i <= n-2
#
# Boundary elements A[0], A[n-1], B[0], B[n-1] are never written.
# Main body is vectorized with AVX (4 doubles per iteration, unaligned
# accesses allowed); the few remaining interior points are done scalar
# with SSE2.  Division by 3.0 is used so results match the scalar
# reference expression exactly.
# ----------------------------------------------------------------------------

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

jacobi1d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ---- setup ------------------------------------------------------------
    movq    %rdi, %rbx                  # rbx = remaining time steps

    movq    %rsi, %r9                   # count = n - 2  (# interior points)
    subq    $2, %r9
    shlq    $3, %r9                     # r9 = 8*count : end offset (bytes)
                                        #               of scalar sweep

    # r13 = 32*nvec = end offset of the vector sweep.
    # nvec  = floor((count-4)/4) + 1  (full 4-wide vectors starting at i=1),
    # 0 when count < 4 (n <= 5).
    movq    %r9, %r13
    subq    $32, %r13                   # 8*(count-4)
    jns     .Lcalc_nv
    xorl    %r13d, %r13d                # no vector work at all
    jmp     .Lnv_done
.Lcalc_nv:
    andq    $-32, %r13                  # 32*floor((count-4)/4)
    addq    $32, %r13                   # 32*nvec
.Lnv_done:

    movq    %rdx, %r14                  # r14 = A
    movq    %rcx, %r15                  # r15 = B

    movsd   .Lthree(%rip), %xmm7        # xmm7 = 3.0
    vbroadcastsd %xmm7, %ymm7           # ymm7 = {3.0, 3.0, 3.0, 3.0}

    # ---- time loop --------------------------------------------------------
.Ltime_loop:
    # Each time step consists of two identical sweeps; the sweep below
    # is entered twice: first with (src,dst) = (A,B), then with (B,A).
    movq    %r14, %r10                  # phase 1: src = A, dst = B
    movq    %r15, %r11
    jmp     .Lphase_start

.Lphase2_setup:
    movq    %r15, %r10                  # phase 2: src = B, dst = A
    movq    %r14, %r11

.Lphase_start:
    xorl    %eax, %eax                  # rax = byte offset of src[j]

    # ---- vector sweep: dst[i..i+3] = (src[i-1]+src[i]+src[i+1])/3 --------
    # rax runs over 32-byte strides while rax < r13.  A vector starting at
    # interior index p = 4k+1 writes p..p+3 and reads src elements p-1..p+4;
    # both stay inside the array.
.Lvec_loop:
    cmpq    %r13, %rax
    jae     .Lvec_end
    vmovupd (%r10,%rax),  %ymm0         # src[j],  src[j+1], src[j+2], src[j+3]
    vmovupd 8(%r10,%rax), %ymm1         # src[j+1], src[j+2], src[j+3], src[j+4]
    vmovupd 16(%r10,%rax),%ymm2         # src[j+2], src[j+3], src[j+4], src[j+5]
    vaddpd  %ymm1, %ymm0, %ymm0         # left + middle
    vaddpd  %ymm2, %ymm0, %ymm0         # + right
    vdivpd  %ymm7, %ymm0, %ymm0         # / 3.0
    vmovupd %ymm0, 8(%r11,%rax)         # dst[j+1..j+4]
    addq    $32, %rax
    jmp     .Lvec_loop

    # ---- scalar sweep for the remaining interior points -------------------
    # Vector part covered interior indices 1..4*nvec, so continue at
    # offset r13+8 (equals offset 8 when the vector loop never ran).
.Lvec_end:
    addq    $8, %rax

.Lscalar_loop:
    cmpq    %r9, %rax
    ja      .Lphase_end                 # done when rax > 8*count
    movsd   -8(%r10,%rax), %xmm0        # src[i-1]
    addsd   (%r10,%rax),   %xmm0        # + src[i]
    addsd   8(%r10,%rax),  %xmm0        # + src[i+1]
    divsd   %xmm7, %xmm0                # / 3.0
    movsd   %xmm0, (%r11,%rax)          # dst[i]
    addq    $8, %rax
    jmp     .Lscalar_loop

.Lphase_end:
    # If we just finished phase 1 (src still == A), set up phase 2 and
    # run the sweep again; otherwise the time step is complete.
    cmpq    %r14, %r10
    je      .Lphase2_setup

    decq    %rbx
    jnz     .Ltime_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   jacobi1d, . - jacobi1d

    .section .rodata
    .align  8
.Lthree:
    .quad   0x4008000000000000          # 3.0
