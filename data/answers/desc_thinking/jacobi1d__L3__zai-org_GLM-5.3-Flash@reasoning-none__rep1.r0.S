/*
 * jacobi1d -- one-dimensional 3-point Jacobi stencil.
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * Each timestep:
 *     for i = 1 .. n-2 :  B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
 *     for i = 1 .. n-2 :  A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
 * Elements 0 and n-1 of both arrays are never written.
 *
 * GNU as (AT&T syntax), System V AMD64 ABI, Linux.
 * Uses AVX/AVX2 only (no AVX-512), makes no calls.
 */

        .section .rodata
        .p2align 5
.Lthree_const:                          # four lanes of the divisor 3.0
        .double 3.0, 3.0, 3.0, 3.0

        .text
        .globl jacobi1d
        .type jacobi1d, @function

        .p2align 4
jacobi1d:
        # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
        #
        # One timestep consists of two one-directional passes:
        #     pass 1:  B[1..n-2] <- avg(A[0..n-1])
        #     pass 2:  A[1..n-2] <- avg(B[1..n-1])   (already-updated B)
        # Every pass reads %rdx and writes %rcx, so swapping the two
        # pointer registers between passes implements both phases.
        # Therefore the whole computation is 2*tsteps passes.
        lea     (%rdi,%rdi), %r8        # number of passes = 2 * tsteps
        test    %r8, %r8
        je      .Ldone                  # defensive: tsteps <= 0

        vmovupd .Lthree_const(%rip), %ymm3   # %ymm3 = {3.0,3.0,3.0,3.0}

        .p2align 4
.Lpass:                                 # ---- one pass: rcx[1..n-2] = avg(rdx) ----
        lea     -2(%rsi), %rax          # m = n - 2 interior elements
        xor     %r10d, %r10d            # %r10 = byte offset of src[i-1]
        mov     %rax, %r9
        shr     $2, %r9                 # number of full 4-wide vector chunks
        je      .Ltail                  # no full chunk -> scalar remainder only

        .p2align 4
.Lvec:                                  # ---- vectorized body, 4 outputs / iter ----
        vmovupd (%rdx,%r10), %ymm0      # src[i-1 .. i+2]
        vmovupd 8(%rdx,%r10), %ymm1     # src[i   .. i+3]
        vmovupd 16(%rdx,%r10), %ymm2    # src[i+1 .. i+4]
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0     # sum of the three neighbours
        vdivpd  %ymm3, %ymm0, %ymm0     # average = sum / 3.0
        vmovupd %ymm0, 8(%rcx,%r10)     # dst[i .. i+3]
        add     $32, %r10
        dec     %r9
        jne     .Lvec

.Ltail:                                 # ---- scalar remainder, m & 3 elements ----
        and     $3, %eax
        je      .Lswap
        .p2align 4
.Lscal:
        vmovsd  (%rdx,%r10), %xmm0      # src[i-1]
        vmovsd  8(%rdx,%r10), %xmm1     # src[i]
        vmovsd  16(%rdx,%r10), %xmm2    # src[i+1]
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0     # sum of the three neighbours
        vdivsd  %xmm3, %xmm0, %xmm0     # average = sum / 3.0
        vmovsd  %xmm0, 8(%rcx,%r10)     # dst[i]
        add     $8, %r10
        dec     %rax
        jne     .Lscal

.Lswap:
        xchg    %rdx, %rcx              # next pass reads what this pass wrote:
                                        # A->B alternates with B->A automatically
        dec     %r8
        jne     .Lpass

.Ldone:
        vzeroupper
        ret

        .size jacobi1d, .-jacobi1d

        .section .note.GNU-stack,"",@progbits
