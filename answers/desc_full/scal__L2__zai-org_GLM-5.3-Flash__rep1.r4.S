# void scal(long n, double a, double *x)
# x[i] *= a for i in [0, n)
#
# System V AMD64 ABI: n in %rdi, a in %xmm0, x in %rdx
#
# Strategy (pure SSE2 - guaranteed available on x86-64, no YMM state
# issues, no OS XSAVE requirements):
#   - Broadcast a into both lanes of an XMM register using SSE2 only
#     (unpcklpd does the duplication without needing the SSE3 movddup).
#   - Process 2 doubles at a time with mulpd.  Loads and stores use
#     movupd (explicitly unaligned-safe), and the multiply is
#     register-to-register, so no alignment fault can occur even if
#     x is not 16-byte aligned.
#   - Handle the remainder (n % 2, 0..1 elements) with a scalar
#     SSE2 epilogue (movsd / mulsd).
#
# Callee-saved registers used: none.
# No calls to other functions.

    .text
    .globl  scal
    .type   scal, @function

scal:
    # %rdi = n  (n >= 1)
    # %xmm0 = a (scalar)
    # %rdx = x  (pointer to output/input vector)

    # Broadcast a into both lanes:  %xmm0 = [a a]
    unpcklpd    %xmm0, %xmm0

    # %rcx = number of full 2-element blocks = n >> 1
    movq        %rdi, %rcx
    shrq        $1, %rcx
    testq       %rcx, %rcx
    jz          .Ltail                  # no full blocks, go to tail

.Lvec_loop:
    movupd      (%rdx), %xmm1           # load 2 doubles (unaligned-safe)
    mulpd       %xmm0, %xmm1            # multiply by a
    movupd      %xmm1, (%rdx)           # store back (unaligned-safe)
    addq        $16, %rdx               # advance by 2 doubles
    decq        %rcx
    jnz         .Lvec_loop

.Ltail:
    # %rdi = tail count = n & 1  (0..1 elements left at %rdx)
    andq        $1, %rdi
    jz          .Ldone

    movsd       (%rdx), %xmm1           # load one double
    mulsd       %xmm0, %xmm1            # multiply by a
    movsd       %xmm1, (%rdx)           # store back

.Ldone:
    ret

    .size   scal, .-scal

    # Mark no executable stack for readelf/ld
    .section .note.GNU-stack,"",@progbits
