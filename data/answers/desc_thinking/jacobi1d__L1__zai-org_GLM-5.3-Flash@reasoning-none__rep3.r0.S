# =============================================================================
# jacobi1d.S — 1-D Jacobi 3-point stencil, AVX (no AVX-512), System V x86-64.
#
#   void jacobi1d(long tsteps, long n, double *A, double *B)
#
# Per timestep (tsteps times):
#     for i in [1, n-2]:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
#     for i in [1, n-2]:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
#
# Argument registers: %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B.
# Only interior elements 1..n-2 are written; the boundary elements
# A[0], A[n-1], B[0], B[n-1] are never touched.
# Only AVX (VEX) instructions are used; no calls, no AVX-512.
# =============================================================================

        .text
        .p2align 4

# -----------------------------------------------------------------------------
# macro PASS src, dst
#   dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0   for 1 <= i <= n-2
#   Reads src[0..n-1] (in-bounds), writes only dst[1..n-2].
#   %rsi (= n) is a read-only input.
#   Clobbers %rax, %r10, %r11, xmm0-xmm3/ymm0-ymm3.
#   %ymm4 must hold {3.0,3.0,3.0,3.0} and is preserved ( divid const 3 ).
# -----------------------------------------------------------------------------
        .macro PASS src, dst
        lea     -2(%rsi), %r10          # r10 = m = n - 2   (interior count)
        mov     %r10, %r11
        and     $-4, %r11               # r11 = vector-part count (m & ~3)

        xor     %eax, %eax              # eax = j, 0..m-1, with i = j+1
        cmp     %r11, %rax
        jge     .Ltail\@                # m < 4: no full 4-lane group

.Lvec\@:                                # ---- 4-lane AVX loop ----
        vmovupd (\src,%rax,8), %ymm0    # src[j .. j+3]   = src[i-1] lane vec
        vmovupd 8(\src,%rax,8), %ymm1   # src[j+1 .. j+4] = src[i]   lane vec
        vmovupd 16(\src,%rax,8), %ymm2  # src[j+2 .. j+5] = src[i+1] lane vec
        vaddpd  %ymm0, %ymm1, %ymm3     # (src[i-1] + src[i])
        vaddpd  %ymm2, %ymm3, %ymm3     #           + src[i+1]
        vdivpd  %ymm4, %ymm3, %ymm3     #           / 3
        vmovupd %ymm3, 8(\dst,%rax,8)   # dst[j+1 .. j+4] = dst[i]   lanes
        add     $4, %rax
        cmp     %r11, %rax
        jl      .Lvec\@

.Ltail\@:                               # ---- 0..3 leftover elements ----
        cmp     %r10, %rax
        jge     .Lpassdone\@
.Lsca\@:
        vmovsd  (\src,%rax,8), %xmm0            # src[i-1]
        vaddsd  8(\src,%rax,8), %xmm0, %xmm0    #  + src[i]
        vaddsd  16(\src,%rax,8), %xmm0, %xmm0   #  + src[i+1]
        vdivsd  %xmm4, %xmm0, %xmm0             #  / 3
        vmovsd  %xmm0, 8(\dst,%rax,8)           # dst[i]
        inc     %rax
        cmp     %r10, %rax
        jl      .Lsca\@
.Lpassdone\@:
        .endm

# -----------------------------------------------------------------------------
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        vbroadcastsd .Lthree(%rip), %ymm4   # ymm4 = {3.0, 3.0, 3.0, 3.0}

        test    %rdi, %rdi                  # (defensive) tsteps <= 0 -> nothing
        jle     .Lret

.Ltimestep:
        PASS    %rdx, %rcx                  # B[1..n-2] <- stencil of A
        PASS    %rcx, %rdx                  # A[1..n-2] <- stencil of new B
        dec     %rdi
        jg      .Ltimestep

.Lret:
        vzeroupper                          # clean upper AVX state before return
        ret
        .size   jacobi1d, .-jacobi1d

# -----------------------------------------------------------------------------
        .section .rodata
        .p2align 3
.Lthree:
        .double 3.0
