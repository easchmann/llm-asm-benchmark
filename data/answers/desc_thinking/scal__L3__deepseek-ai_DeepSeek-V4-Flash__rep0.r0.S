# scal(long n, double a, double *x)
# x[i] *= a  for i in [0, n)
# System V AMD64: rdi = n, xmm0 = a, rsi = x

    .text
    .globl scal
    .type scal, @function
scal:
    # No stack frame needed (leaf function, no callee-saved regs used)

    # Handle n = 1 specially? Instead loop handles all n >= 1.
    # Vectorize with SSE2 (4 doubles), fallback for remainder.

    movq    %rdi, %rcx          # rcx = n (loop counter for scalar tail)
    movq    %rsi, %rdx          # rdx = x pointer
    movapd  %xmm0, %xmm1        # duplicate a into both lanes: (a, a)
    pshufd  $0x00, %xmm0, %xmm1 # xmm1 = {a, a, a, a} for SSE2 (4 doubles)

    # Main vector loop: process 4 doubles at a time
    movq    %rcx, %rax
    shrq    $2, %rax            # rax = n / 4
    testq   %rax, %rax
    jz      .Lscalar_tail

    # Align? Not required, just loop unaligned.

.Lvector_loop:
    movupd  (%rdx), %xmm2       # load 2 doubles
    mulpd   %xmm1, %xmm2        # multiply both by a
    movupd  %xmm2, (%rdx)       # store back

    movupd  16(%rdx), %xmm3     # load next 2 doubles
    mulpd   %xmm1, %xmm3
    movupd  %xmm3, 16(%rdx)

    addq    $32, %rdx           # advance 4 doubles
    decq    %rax
    jnz     .Lvector_loop

.Lscalar_tail:
    # Handle remaining 0..3 elements (n % 4)
    andq    $3, %rcx
    jz      .Ldone

.Ltail_loop:
    movsd   (%rdx), %xmm4
    mulsd   %xmm0, %xmm4        # multiply scalar by a (xmm0 holds original a)
    movsd   %xmm4, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ltail_loop

.Ldone:
    ret
.size scal, .-scal
