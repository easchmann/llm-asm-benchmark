# =============================================================================
#  void jacobi1d(long tsteps, long n, double *A, double *B)
#
#  1-D Jacobi stencil, two sweeps per time step:
#      for (t = 0; t < tsteps; t++) {
#          for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
#          for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
#      }
#
#  Elements 0 and n-1 of both arrays are read-only boundary values and are
#  never written.  A and B do not overlap.  n >= 3, tsteps >= 1.
#
#  GNU assembler, AT&T syntax, x86-64 System V (Linux).
#  Uses AVX (256-bit) only - no AVX-512.  Floating-point evaluation order
#  (left-to-right adds, then an IEEE divide by 3.0, per element) matches the
#  C reference exactly, so results are bit-identical.
# =============================================================================

        .text
        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function

# ----------------------------------------------------------------------------
# macro JACOBI_PHASE src, dst
#
#   dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0    for i = 1 .. n-2
#
# Fixed state (set up once in the prologue):
#   %r15 = m >> 2   number of full 4-lane vector blocks  (m = n - 2)
#   %rbp = m & 3    number of trailing inner elements done in scalar fashion
#   %ymm4 = {3.0, 3.0, 3.0, 3.0}
#
# Clobbers: %rax %rcx %rdx %rsi %rdi %xmm0-%xmm2 / %ymm0-%ymm2
# ----------------------------------------------------------------------------
        .macro  JACOBI_PHASE src, dst
        mov     \src, %rsi                  # source array base
        mov     \dst, %rdi                  # destination array base
        mov     %r15, %rdx
        shl     $5, %rdx                    # %rdx = 32*(m/4): byte length of the
                                            # vector part == start offset of the
                                            # scalar tail

        xor     %eax, %eax                  # %rax = byte offset of current block
        test    %r15, %r15
        je      .Ltail\@                    # tiny n: no full 4-lane block

.Lvec\@:
        vmovupd (%rsi,%rax), %ymm0          # src[i-1 .. i+2]
        vmovupd 8(%rsi,%rax), %ymm1         # src[i   .. i+3]
        vmovupd 16(%rsi,%rax), %ymm2        # src[i+1 .. i+4]
        vaddpd  %ymm1, %ymm0, %ymm0         # src[i-1] + src[i]
        vaddpd  %ymm2, %ymm0, %ymm0         #           + src[i+1]
        vdivpd  %ymm4, %ymm0, %ymm0         #           / 3.0
        vmovupd %ymm0, 8(%rdi,%rax)         # dst[i .. i+3]
        add     $32, %rax
        cmp     %rdx, %rax
        jb      .Lvec\@

.Ltail\@:
        mov     %rbp, %rcx                  # trailing inner elements (0..3)
        test    %rcx, %rcx
        je      .Lphase_done\@
.Lscl\@:
        vmovsd  (%rsi,%rdx), %xmm0          # src[i-1]
        vmovsd  8(%rsi,%rdx), %xmm1         # src[i]
        vmovsd  16(%rsi,%rdx), %xmm2        # src[i+1]
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, 8(%rdi,%rdx)         # dst[i]
        add     $8, %rdx
        dec     %rcx
        jne     .Lscl\@
.Lphase_done\@:
        .endm

# ----------------------------------------------------------------------------
# jacobi1d:  %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
# ----------------------------------------------------------------------------
jacobi1d:
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r12                  # remaining time-step counter
        mov     %rdx, %r13                  # A
        mov     %rcx, %r14                  # B
        lea     -2(%rsi), %rax              # m = n - 2  (inner elements, >= 1)
        mov     %rax, %r15
        mov     %rax, %rbp
        shr     $2, %r15                    # full 4-lane vector blocks = m / 4
        and     $3, %rbp                    # scalar tail elements      = m % 4
        test    %rax, %rax
        jns     .Largs_ok                   # defensive (n >= 3 by contract)
        xor     %r15d, %r15d
        xor     %ebp, %ebp
.Largs_ok:

        movabs  $0x4008000000000000, %rax   # IEEE-754 bit pattern of 3.0
        vmovq   %rax, %xmm4
        vbroadcastsd %xmm4, %ymm4           # %ymm4 = {3.0, 3.0, 3.0, 3.0}

.Ltime_loop:
        JACOBI_PHASE %r13, %r14             # B[1..n-2] = stencil(A)  (A untouched)
        JACOBI_PHASE %r14, %r13             # A[1..n-2] = stencil(fresh B)
        dec     %r12
        jne     .Ltime_loop

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        ret

        .size   jacobi1d, .-jacobi1d

        .section .note.GNU-stack,"",@progbits
