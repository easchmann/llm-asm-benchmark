# jacobi1d - 3-point Jacobi stencil, two half-steps per time step:
#   Phase 1:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for 1 <= i <= n-2
#   Phase 2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for 1 <= i <= n-2
# Boundary elements A[0], A[n-1], B[0], B[n-1] are never written.
#
# GNU assembler (AT&T syntax), System V AMD64 ABI, Linux.
# Uses SSE2 only (no AVX-512).

    .text
    .globl jacobi1d
    .type  jacobi1d, @function

# ---------------------------------------------------------------------------
# Macro: STENCIL_BODY
#   %rdx = source array (src), %rcx = destination array (dst)
#   %r8  = m = n - 2 (number of interior points)   [unchanged by macro]
#   %r9  = byte offset of last interior element (scalar tail), i.e. (n-3)*8
#   %r10 = number of 2-element vector iterations = m / 2
#   %xmm3= { 3.0, 3.0 }
#   Clobbers: %rax, %r11, %xmm0, %xmm1, %xmm2
#   Vector iterations handle interior pairs (i, i+1) for i = 1, 3, 5, ...
#   A scalar tail handles the last interior point when m is odd (i = n-2).
# ---------------------------------------------------------------------------
.macro STENCIL_BODY
    xorl  %eax, %eax              # rax = byte offset, starts at 0
    movq  %r10, %r11              # r11 = remaining vector iterations
    testq %r11, %r11
    je    .Ltail\@

.Lvec\@:
    movupd (%rdx,%rax),  %xmm0    # src[i-1], src[i]
    movupd 8(%rdx,%rax), %xmm1    # src[i],   src[i+1]
    movupd 16(%rdx,%rax),%xmm2    # src[i+1], src[i+2]
    addpd %xmm1, %xmm0            # (src[i-1]+src[i]), (src[i]+src[i+1])
    addpd %xmm2, %xmm0            # sums for i and i+1
    divpd %xmm3, %xmm0            # divide by 3.0
    movupd %xmm0, (%rcx,%rax)     # dst[i], dst[i+1]
    addq  $16, %rax               # advance two doubles
    subq  $1, %r11
    jne   .Lvec\@

.Ltail\@:
    testq $1, %r8                 # odd number of interior points?
    je    .Ldone\@
    movsd (%rdx,%r9),  %xmm0      # src[n-3]
    addsd 8(%rdx,%r9), %xmm0      # + src[n-2]
    addsd 16(%rdx,%r9),%xmm0      # + src[n-1]
    divsd %xmm3, %xmm0            # / 3.0
    movsd %xmm0, (%rcx,%r9)       # dst[n-2]
.Ldone\@:
.endm

jacobi1d:
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    leaq -2(%rsi), %r8            # r8  = m = n - 2 (interior point count)
    movq %r8, %r10
    shrq $1, %r10                 # r10 = floor(m / 2) vector iterations
    leaq -3(%rsi), %r9
    salq $3, %r9                  # r9  = (n-3)*8, byte offset of element n-3
    movupd .Lthree(%rip), %xmm3   # xmm3 = { 3.0, 3.0 }

.Louter_loop:
    # Phase 1: B <- f(A)   (src = A in rdx, dst = B in rcx)
    STENCIL_BODY

    # Phase 2: A <- f(B)   (swap so src = B, dst = A)
    xchgq %rdx, %rcx
    STENCIL_BODY
    xchgq %rdx, %rcx

    subq $1, %rdi
    jne  .Louter_loop

    ret
    .size jacobi1d, . - jacobi1d

    .section .rodata
    .align 16
.Lthree:
    .double 3.0
    .double 3.0

    .section .note.GNU-stack,"",@progbits
