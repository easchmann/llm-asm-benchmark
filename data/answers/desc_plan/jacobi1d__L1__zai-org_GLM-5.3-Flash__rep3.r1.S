/* jacobi1d(tsteps, n, A, B)
   void jacobi1d(long tsteps, long n, double *A, double *B)
   System V ABI: rdi = tsteps, rsi = n, rdx = A, rcx = B
   Elements 0 and n-1 of both A and B are never written. */

        .section .rodata
        .align 32
.Lthree:
        .double 3.0
        .double 3.0
        .double 3.0
        .double 3.0

        .text
        .globl jacobi1d
        .type jacobi1d, @function
        .p2align 4
jacobi1d:
        /* if (n < 3) there is no interior; return immediately */
        cmpq    $3, %rsi
        jl      .Lret

        /* ymm3 = {3.0 x4}; low lane also serves scalar divsd */
        vbroadcastsd .Lthree(%rip), %ymm3

.Lts_top:
        /* ---- precompute loop bounds for this pass ----
           m = n - 2 (interior count)
           vec_iters = m >> 2
           r9 = 8 + 32*vec_iters : exclusive end offset of vector loop */
        leaq    -2(%rsi), %rax
        shrq    $2, %rax
        movq    %rax, %r9
        shlq    $5, %r9
        addq    $8, %r9
        /* r10 = 8*(n-1) : exclusive end offset of scalar remainder loop */
        leaq    -8(,%rsi,8), %r10
        movq    $8, %r8

        /* ===== Pass 1: B[i] = avg(A[i-1], A[i], A[i+1]) ===== */
.Lv1:
        cmpq    %r9, %r8
        jae     .Ls1
        vmovupd -8(%rdx,%r8), %ymm0
        vmovupd (%rdx,%r8), %ymm1
        vmovupd 8(%rdx,%r8), %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx,%r8)
        addq    $32, %r8
        jmp     .Lv1
.Ls1:
        cmpq    %r10, %r8
        jae     .Ldone1
        movsd   -8(%rdx,%r8), %xmm0
        addsd   (%rdx,%r8), %xmm0
        addsd   8(%rdx,%r8), %xmm0
        divsd   %xmm3, %xmm0
        movsd   %xmm0, (%rcx,%r8)
        addq    $8, %r8
        jmp     .Ls1
.Ldone1:

        /* ===== Pass 2: A[i] = avg(B[i-1], B[i], B[i+1]) =====
           same bounds recomputed; rdx (A) and rcx (B) roles swapped */
        leaq    -2(%rsi), %rax
        shrq    $2, %rax
        movq    %rax, %r9
        shlq    $5, %r9
        addq    $8, %r9
        leaq    -8(,%rsi,8), %r10
        movq    $8, %r8

.Lv2:
        cmpq    %r9, %r8
        jae     .Ls2
        vmovupd -8(%rcx,%r8), %ymm0
        vmovupd (%rcx,%r8), %ymm1
        vmovupd 8(%rcx,%r8), %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx,%r8)
        addq    $32, %r8
        jmp     .Lv2
.Ls2:
        cmpq    %r10, %r8
        jae     .Ldone2
        movsd   -8(%rcx,%r8), %xmm0
        addsd   (%rcx,%r8), %xmm0
        addsd   8(%rcx,%r8), %xmm0
        divsd   %xmm3, %xmm0
        movsd   %xmm0, (%rdx,%r8)
        addq    $8, %r8
        jmp     .Ls2
.Ldone2:

        /* ---- next timestep ---- */
        decq    %rdi
        jnz     .Lts_top
.Lret:
        ret

        .size   jacobi1d, .-jacobi1d
