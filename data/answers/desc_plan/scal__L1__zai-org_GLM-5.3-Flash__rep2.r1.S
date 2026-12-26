/*
 * scal(long n, double a, double *x)
 *
 * x[i] <- a * x[i] for i = 0 .. n-1, in place.
 *
 * System V AMD64 ABI:  n in RDI, a in XMM0 (low 64 bits), x in RSI.
 * GNU assembler, AT&T syntax, x86-64 Linux.
 *
 * Uses an AVX (4 doubles/iteration) path if the OS and CPU both support
 * AVX (CPUID leaf 1, ECX bits 28/27 + XGETBV check of XCR0), otherwise
 * an SSE2 (2 doubles/iteration) path.  The remaining n mod V elements
 * (V = 4 or 2) are handled by a scalar loop, followed by the vector
 * loop over floor(n/V) chunks.
 *
 * NOTE: XGETBV reads XCR[ECX], so ECX must be zeroed before it is
 * executed (previously it held leftover CPUID feature bits, causing a
 * #GP -> SIGSEGV).  CPUID also clobbers EBX, which is callee-saved, so
 * RBX is pushed/popped around the CPUID.
 *
 * Clobbers only caller-saved registers:  RAX, RCX, RDX, RSI, RDI and
 * XMM/YMM registers (RBX is saved/restored around the CPUID).  No
 * stack frame, no calls except none at all; CPUID/XGETBV are
 * instructions, not calls.
 */

    .text
    .globl  scal
    .type   scal, @function
scal:
    /*
     * Runtime AVX check.  CPUID clobbers EAX, EBX, ECX, EDX; save RBX.
     * RDI, RSI and XMM0 are untouched by CPUID/XGETBV.
     */
    pushq   %rbx
    movl    $1, %eax
    cpuid                       # ECX = feature bits leaf 1
    testl   $(1 << 28), %ecx    # AVX supported by CPU?
    jz      .Lsse_path
    testl   $(1 << 27), %ecx    # OSXSAVE (XGETBV usable, OS enables)?
    jz      .Lsse_path
    /*
     * XGETBV reads XCR[ECX]; must select XCR0 explicitly.
     */
    xorl    %ecx, %ecx
    xgetbv                      # EDX:EAX = XCR0
    popq    %rbx                # restore callee-saved RBX before use
    andl    $0x6, %eax          # bits 1 (SSE state) and 2 (AVX/YMM state)
    cmpl    $0x6, %eax          # OS saves/restores YMM state?
    jne     .Lsse_path

/* ------------------------------------------------------------------ */
/* AVX path: V = 4 doubles per vector iteration                       */
/* ------------------------------------------------------------------ */
    vbroadcastsd %xmm0, %ymm0   # a replicated into all four lanes

    movq    %rdi, %rcx          # RCX = n
    movq    %rdi, %rdx
    andq    $3, %rcx            # RCX = n mod 4   (scalar remainder count)
    shrq    $2, %rdx            # RDX = n / 4     (vector trip count)

    /* Scalar tail: first (n mod 4) elements */
    testq   %rcx, %rcx
    je      .Lavx_main
.Lavx_scalar:
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lavx_scalar

.Lavx_main:
    /* Vector loop: floor(n/4) chunks of 4 doubles */
    testq   %rdx, %rdx
    je      .Lavx_done
.Lavx_vec:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    decq    %rdx
    jnz     .Lavx_vec
.Lavx_done:
    vzeroupper                  # avoid AVX/SSE transition penalty
    ret

/* ------------------------------------------------------------------ */
/* SSE2 path: V = 2 doubles per vector iteration                      */
/* ------------------------------------------------------------------ */
.Lsse_path:
    popq    %rbx                # pop the RBX we pushed at entry
    unpcklpd %xmm0, %xmm0       # a in both lanes of XMM0

    movq    %rdi, %rcx          # RCX = n
    movq    %rdi, %rdx
    andq    $1, %rcx            # RCX = n mod 2   (scalar remainder count)
    shrq    $1, %rdx            # RDX = n / 2     (vector trip count)

    /* Scalar tail: first (n mod 2) elements */
    testq   %rcx, %rcx
    je      .Lsse_main
.Lsse_scalar:
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lsse_scalar

.Lsse_main:
    /* Vector loop: floor(n/2) chunks of 2 doubles */
    testq   %rdx, %rdx
    je      .Lsse_done
.Lsse_vec:
    movupd  (%rsi), %xmm1
    mulpd   %xmm0, %xmm1
    movupd  %xmm1, (%rsi)
    addq    $16, %rsi
    decq    %rdx
    jnz     .Lsse_vec
.Lsse_done:
    ret

    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
