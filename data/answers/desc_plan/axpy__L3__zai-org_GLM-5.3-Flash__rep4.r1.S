# void axpy(long n, double a, const double *x, double *y)
# y[i] += a * x[i], for i in [0, n)
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
# Uses AVX (4 doubles/iteration) if available at runtime; otherwise falls
# back to an SSE2 path (2 doubles/iteration). Scalar tail handles remainders.
# No calls, no stack frame, no callee-saved registers.

    .text
    .globl axpy
    .p2align 4
    .type  axpy, @function
axpy:
    # Args: n=%rdi, a = low half of %xmm0, x=%rsi, y=%rdx
    # Runtime detection uses cpuid, which clobbers %rbx AND %rdx
    # (cpuid leaf 1 returns feature flags in %edx). Save both.
    pushq %rbx
    pushq %rdx

    movl  $1, %eax
    cpuid                          # ecx bit28 = AVX, bit27 = OSXSAVE
    andl  $0x18000000, %ecx
    cmpl  $0x18000000, %ecx
    jne   .Lnoavx

    # Check XCR0: OS must save/restore XMM (bit1) and YMM (bit2) state.
    xorl  %ecx, %ecx
    .byte 0x0f, 0x01, 0xd0         # xgetbv  -> edx:eax = XCR0
    andl  $0x6, %eax
    cmpl  $0x6, %eax
    jne   .Lnoavx

    popq  %rdx
    popq  %rbx
    jmp   .Lavx

.Lnoavx:
    popq  %rdx
    popq  %rbx
    jmp   .Lsse

# ==========================================================================
# AVX path: 4 doubles per iteration (32 bytes), scalar tail for n mod 4
# ==========================================================================
.Lavx:
    # Broadcast a into ymm8 using only AVX1 instructions.
    # (vbroadcastsd xmm->ymm is an AVX2-only form; vbroadcastsd m64->ymm
    #  is AVX1, so stash a on the stack and broadcast from memory.)
    subq  $8, %rsp
    movsd  %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm8     # ymm8 = {a,a,a,a} (low lane also = a)
    addq  $8, %rsp

    movq  %rdi, %rax
    andq  $3, %rax                 # rax = n mod 4 (tail count)
    subq  %rax, %rdi               # rdi = bulk element count (multiple of 4)
    jz    .Lavx_tail

    .p2align 4
.Lavx_loop:
    vmovupd (%rsi), %ymm0          # load 4 doubles of x
    vmulpd  %ymm8, %ymm0, %ymm0    # *= a
    vaddpd  (%rdx), %ymm0, %ymm0   # += 4 doubles of y
    vmovupd %ymm0, (%rdx)          # store back to y
    addq   $32, %rsi
    addq   $32, %rdx
    subq   $4, %rdi
    jnz    .Lavx_loop

.Lavx_tail:
    testq %rax, %rax
    jz    .Lavx_done
    movq  %rax, %rcx               # rcx = remaining element count (1..3)

.Lavx_tail_loop:
    vmovsd (%rsi), %xmm1           # load x[i]
    vmulsd %xmm8, %xmm1, %xmm1     # *= a  (xmm8 low lane holds a)
    vaddsd (%rdx), %xmm1, %xmm1    # += y[i]
    vmovsd %xmm1, (%rdx)           # store y[i]
    addq   $8, %rsi
    addq   $8, %rdx
    subq   $1, %rcx
    jnz    .Lavx_tail_loop

.Lavx_done:
    vzeroupper                     # clean upper halves before returning
    ret

# ==========================================================================
# SSE2 fallback: 2 doubles per iteration (16 bytes), scalar tail for odd n
# ==========================================================================
.Lsse:
    movsd    %xmm0, %xmm8
    unpcklpd %xmm8, %xmm8          # xmm8 = {a,a}

    movq  %rdi, %rax
    andq  $1, %rax                 # rax = n mod 2 (tail count)
    subq  %rax, %rdi               # rdi = bulk element count (multiple of 2)
    jz    .Lsse_tail

    .p2align 4
.Lsse_loop:
    movupd (%rsi), %xmm0           # load 2 doubles of x
    mulpd  %xmm8, %xmm0            # *= a
    addpd  (%rdx), %xmm0           # += 2 doubles of y
    movupd %xmm0, (%rdx)           # store back to y
    addq   $16, %rsi
    addq   $16, %rdx
    subq   $2, %rdi
    jnz    .Lsse_loop

.Lsse_tail:
    testq %rax, %rax
    jz    .Ldone

    movsd  (%rsi), %xmm1           # single remaining element
    mulsd  %xmm8, %xmm1
    addsd  (%rdx), %xmm1
    movsd  %xmm1, (%rdx)

.Ldone:
    ret

    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
