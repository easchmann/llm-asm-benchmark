# nrm2(long n, const double *x) -> double   (sqrt of sum of squares)
# GNU assembler, AT&T syntax, x86-64 System V Linux.
#
# Register plan:
#   %rdi = n (in), %rsi = x (in, kept as constant base)
#   %rdx = 64-bit byte offset into x (offset-accumulator addressing)
#   %rax = loop counter (blocks/elements remaining)
#   %r10 = element count of scalar tail (caller-saved, free to use)
#   %r11 = scratch during CPU feature check
#   %xmm0 / %ymm0 = running accumulator; holds return value at the end
# No callee-saved registers are used -> no stack frame, simple epilogue.

    .text
    .globl nrm2
    .type   nrm2, @function
nrm2:
    # ---- CPU feature dispatch: AVX (256-bit) if OS+CPU support YMM,
    # ---- else SSE2 (128-bit) baseline. CPUID clobbers %rbx -> save it.
    pushq   %rbx
    movl    $1, %eax
    cpuid                        # ECX[28]=AVX, ECX[27]=OSXSAVE
    movq    %rcx, %r11
    andl    $0x18000000, %r11d   # AVX | OSXSAVE
    cmpl    $0x18000000, %r11d
    jne     .Lsse_path
    xorl    %ecx, %ecx
    xgetbv                       # EDX:EAX = XCR0
    andl    $0x6, %eax           # XMM (bit1) + YMM (bit2) state enabled?
    cmpl    $0x6, %eax
    jne     .Lsse_path
    popq    %rbx
    jmp     .Lavx_path
.Lsse_path:
    popq    %rbx
    # fall through to SSE2 kernel

# ============================================================
# SSE2 path: LTPB = 2 doubles per vector iteration.
#   FULL = n >> 1, TAIL = n & 1
# ============================================================
    movq    %rdi, %rax
    shrq    $1, %rax             # FULL = n / 2
    movq    %rdi, %r10
    andq    $1, %r10             # TAIL = n % 2
    xorl    %edx, %edx           # byte offset = 0
    xorpd   %xmm0, %xmm0         # zero accumulator
    testq   %rax, %rax
    je      .Lsse_tail           # FULL == 0 -> no vector work at all
.Lsse_vec:
    movupd  (%rsi,%rdx), %xmm1   # unaligned load, 2 doubles
    mulpd   %xmm1, %xmm1         # square both lanes
    addpd   %xmm1, %xmm0         # accumulate
    addq    $16, %rdx            # advance 2*8 bytes
    decq    %rax
    jne     .Lsse_vec
    # horizontal reduce 2 lanes -> 1 lane
    movapd  %xmm0, %xmm1         # register-to-register move (alignment N/A)
    unpckhpd %xmm1, %xmm1        # xmm1 = {high, high}
    addsd   %xmm1, %xmm0         # fold high lane into low lane
.Lsse_tail:
    testq   %r10, %r10
    je      .Lsse_done
.Lsse_tail_loop:
    movsd   (%rsi,%rdx), %xmm1   # scalar load x[i]
    mulsd   %xmm1, %xmm1         # square
    addsd   %xmm1, %xmm0         # accumulate into low lane
    addq    $8, %rdx             # advance 8 bytes
    decq    %r10
    jne     .Lsse_tail_loop
.Lsse_done:
    sqrtsd  %xmm0, %xmm0         # sqrt in low lane of %xmm0
    ret

# ============================================================
# AVX path: LTPB = 4 doubles per vector iteration.
#   FULL = n >> 2, TAIL = n & 3
# ============================================================
.Lavx_path:
    movq    %rdi, %rax
    shrq    $2, %rax             # FULL = n / 4
    movq    %rdi, %r10
    andq    $3, %r10             # TAIL = n % 4
    xorl    %edx, %edx           # byte offset = 0
    vpxor   %ymm0, %ymm0, %ymm0  # zero 256-bit accumulator
    testq   %rax, %rax
    je      .Lavx_tail           # FULL == 0 -> tail handles everything
.Lavx_vec:
    vmovupd (%rsi,%rdx), %ymm1   # unaligned 256-bit load (4 doubles)
    vmulpd  %ymm1, %ymm1, %ymm2  # square all 4 lanes
    vaddpd  %ymm2, %ymm0, %ymm0  # accumulate
    addq    $32, %rdx            # advance 4*8 bytes
    decq    %rax
    jne     .Lavx_vec
    # horizontal reduce 4 lanes -> 1 lane (fixed sequence, no loop)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0  # lanes: {a0+a2, a1+a3}
    vpermilpd $1, %xmm0, %xmm1   # xmm1 = {xmm0[1], xmm0[0]}
    vaddsd  %xmm1, %xmm0, %xmm0  # full sum in low lane
.Lavx_tail:
    testq   %r10, %r10
    je      .Lavx_done
.Lavx_tail_loop:
    vmovsd  (%rsi,%rdx), %xmm1   # scalar load x[i]
    vmulsd  %xmm1, %xmm1, %xmm1  # square
    vaddsd  %xmm1, %xmm0, %xmm0  # accumulate into low lane
    addq    $8, %rdx             # advance 8 bytes
    decq    %r10
    jne     .Lavx_tail_loop
.Lavx_done:
    vsqrtsd %xmm0, %xmm0, %xmm0  # sqrt in low lane of %xmm0
    vzeroupper                   # clear upper YMM halves (AVX hygiene)
    ret

    .size   nrm2, .-nrm2
