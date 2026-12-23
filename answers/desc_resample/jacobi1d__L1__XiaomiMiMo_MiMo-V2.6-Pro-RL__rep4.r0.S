# void jacobi1d(long tsteps, long n, double *A, double *B);
#
# System V AMD64 ABI arguments:
#     rdi = tsteps (>= 1)
#     rsi = n      (>= 3)
#     rdx = A      (n doubles, in/out)
#     rcx = B      (n doubles, in/out)
#
# repeated tsteps times:
#     for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
#     for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
#
# A[0], A[n-1], B[0], B[n-1] are boundary values and are never written.
# A and B do not overlap.
#
# The interior sweeps are vectorised in chunks of 4 doubles (AVX) or
# 2 doubles (SSE2 fallback), with a scalar tail (0..3 elements).  The
# accumulation order is always (x0 + x1) + x2 and the division is a real
# IEEE division by 3.0 (no reciprocal approximation), so every element is
# bit-identical to the scalar C reference computation.
#
# The AVX path is selected at run time via CPUID/XGETBV; otherwise the
# guaranteed-present SSE2 path is used.

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:

        # ---- guard degenerate arguments ----
        cmpq    $1, %rdi
        jl      .Lret
        cmpq    $3, %rsi
        jl      .Lret

        # ---- AVX / OS YMM state probe (cpuid + xgetbv) ----
        pushq   %rbx                    # cpuid clobbers rbx (callee-saved)
        movl    $1, %eax
        cpuid
        xorl    %eax, %eax              # 0 == "no AVX"
        testl   $0x10000000, %ecx       # CPUID.1:ECX.28 = AVX
        jz      .Lf_done
        testl   $0x08000000, %ecx       # CPUID.1:ECX.27 = OSXSAVE
        jz      .Lf_done
        xorl    %ecx, %ecx              # XCR0
        xgetbv
        andl    $6, %eax                # XMM (bit 0) + YMM (bit 1)
        cmpl    $6, %eax
        sete    %al
        movzbl  %al, %eax
.Lf_done:
        popq    %rbx
        testl   %eax, %eax
        jnz     .Lavx

# ==================================================================
# SSE2 path: 2 doubles per vector   (always available on x86-64)
# ==================================================================
.Lsse:
        movupd  .LC3(%rip), %xmm7       # (3.0, 3.0)
        movq    %rsi, %r10
        subq    $4, %r10
        sarq    $1, %r10
        incq    %r10                    # number of 2-wide chunks per sweep

.Lsse_out:
        # -------- sweep 1: A -> B --------
        movq    %rdx, %rax              # &A[q]
        leaq    8(%rcx), %r8            # &B[q+1]
        movq    %r10, %r9
        leaq    -24(%rdx,%rsi,8), %r11  # &A[n-3] (inclusive tail limit)
        testq   %r9, %r9
        jle     .Lsse_t1
        .p2align 4
.Lsse_v1:
        movupd  (%rax), %xmm0           # A[q   .. q+1]
        addpd   8(%rax), %xmm0          # A[q+1 .. q+2]
        addpd   16(%rax), %xmm0         # A[q+2 .. q+3]
        divpd   %xmm7, %xmm0
        movupd  %xmm0, (%r8)            # B[q+1 .. q+2]
        addq    $16, %rax
        addq    $16, %r8
        decq    %r9
        jnz     .Lsse_v1
.Lsse_t1:
        cmpq    %r11, %rax
        ja      .Lsse_s2
.Lsse_c1:
        movsd   (%rax), %xmm0
        addsd   8(%rax), %xmm0
        addsd   16(%rax), %xmm0
        divsd   %xmm7, %xmm0
        movsd   %xmm0, (%r8)
        addq    $8, %rax
        addq    $8, %r8
        cmpq    %r11, %rax
        jbe     .Lsse_c1

        # -------- sweep 2: B -> A --------
.Lsse_s2:
        movq    %rcx, %rax
        leaq    8(%rdx), %r8
        movq    %r10, %r9
        leaq    -24(%rcx,%rsi,8), %r11  # &B[n-3]
        testq   %r9, %r9
        jle     .Lsse_t2
        .p2align 4
.Lsse_v2:
        movupd  (%rax), %xmm0
        addpd   8(%rax), %xmm0
        addpd   16(%rax), %xmm0
        divpd   %xmm7, %xmm0
        movupd  %xmm0, (%r8)
        addq    $16, %rax
        addq    $16, %r8
        decq    %r9
        jnz     .Lsse_v2
.Lsse_t2:
        cmpq    %r11, %rax
        ja      .Lsse_nxt
.Lsse_c2:
        movsd   (%rax), %xmm0
        addsd   8(%rax), %xmm0
        addsd   16(%rax), %xmm0
        divsd   %xmm7, %xmm0
        movsd   %xmm0, (%r8)
        addq    $8, %rax
        addq    $8, %r8
        cmpq    %r11, %rax
        jbe     .Lsse_c2

.Lsse_nxt:
        decq    %rdi
        jnz     .Lsse_out
        jmp     .Lret

# ==================================================================
# AVX path: 4 doubles per vector
# ==================================================================
.Lavx:
        vbroadcastsd .LC3(%rip), %ymm8  # 3.0 in all four lanes
        movq    %rsi, %r10
        subq    $6, %r10
        sarq    $2, %r10
        incq    %r10                    # number of 4-wide chunks per sweep

.Lavx_out:
        # -------- sweep 1: A -> B --------
        movq    %rdx, %rax              # &A[q]
        leaq    8(%rcx), %r8            # &B[q+1]
        movq    %r10, %r9
        leaq    -24(%rdx,%rsi,8), %r11  # &A[n-3] (inclusive tail limit)
        testq   %r9, %r9
        jle     .Lavx_t1
        .p2align 4
.Lavx_v1:
        vmovupd (%rax), %ymm0           # A[q   .. q+3]
        vaddpd  8(%rax), %ymm0, %ymm0   # A[q+1 .. q+4]
        vaddpd  16(%rax), %ymm0, %ymm0  # A[q+2 .. q+5]
        vdivpd  %ymm8, %ymm0, %ymm0
        vmovupd %ymm0, (%r8)            # B[q+1 .. q+4]
        addq    $32, %rax
        addq    $32, %r8
        decq    %r9
        jnz     .Lavx_v1
.Lavx_t1:
        cmpq    %r11, %rax
        ja      .Lavx_s2
.Lavx_c1:
        vmovsd  (%rax), %xmm0
        vaddsd  8(%rax), %xmm0, %xmm0
        vaddsd  16(%rax), %xmm0, %xmm0
        vdivsd  %xmm8, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8)
        addq    $8, %rax
        addq    $8, %r8
        cmpq    %r11, %rax
        jbe     .Lavx_c1

        # -------- sweep 2: B -> A --------
.Lavx_s2:
        movq    %rcx, %rax
        leaq    8(%rdx), %r8
        movq    %r10, %r9
        leaq    -24(%rcx,%rsi,8), %r11  # &B[n-3]
        testq   %r9, %r9
        jle     .Lavx_t2
        .p2align 4
.Lavx_v2:
        vmovupd (%rax), %ymm0
        vaddpd  8(%rax), %ymm0, %ymm0
        vaddpd  16(%rax), %ymm0, %ymm0
        vdivpd  %ymm8, %ymm0, %ymm0
        vmovupd %ymm0, (%r8)
        addq    $32, %rax
        addq    $32, %r8
        decq    %r9
        jnz     .Lavx_v2
.Lavx_t2:
        cmpq    %r11, %rax
        ja      .Lavx_nxt
.Lavx_c2:
        vmovsd  (%rax), %xmm0
        vaddsd  8(%rax), %xmm0, %xmm0
        vaddsd  16(%rax), %xmm0, %xmm0
        vdivsd  %xmm8, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8)
        addq    $8, %rax
        addq    $8, %r8
        cmpq    %r11, %rax
        jbe     .Lavx_c2

.Lavx_nxt:
        decq    %rdi
        jnz     .Lavx_out
        vzeroupper
        jmp     .Lret

.Lret:
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 3
.LC3:
        .double 3.0
        .double 3.0

        .section .note.GNU-stack,"",@progbits
