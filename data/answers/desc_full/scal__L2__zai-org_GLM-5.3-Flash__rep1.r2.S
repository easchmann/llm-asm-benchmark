# void scal(long n, double a, double *x)
# x[i] *= a for i in [0, n)
#
# System V AMD64 ABI: n in %rdi, a in %xmm0, x in %rdx
#
# Strategy:
#   - Broadcast the scalar a into a full YMM register using only
#     base-AVX instructions (vmovddup + vinsertf128; the register
#     form of vbroadcastsd is AVX2, so it is avoided for safety).
#   - Process 4 doubles at a time with 256-bit AVX.  Loads and
#     stores use vmovupd (explicitly unaligned-safe), and the
#     multiply is register-to-register, so no alignment fault (#GP
#     -> SIGSEGV) can occur even if x is not 32-byte aligned.
#   - Handle the remainder (n % 4, 0..3 elements) with a simple
#     scalar SSE2 loop (movsd / mulsd).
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

    # Build broadcast of a:
    #   %xmm1 = [a a]                    (duplicate low double)
    #   %ymm0 = [a a a a]                (insert xmm1 in high lane)
    vmovddup    %xmm0, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm0

    # %rcx = number of full 4-element blocks = n >> 2
    movq        %rdi, %rcx
    shrq        $2, %rcx
    testq       %rcx, %rcx
    jz          .Ltail                  # no full blocks, go to tail

.Lvec_loop:
    vmovupd     (%rdx), %ymm1           # load 4 doubles (unaligned-safe)
    vmulpd      %ymm0, %ymm1, %ymm1     # multiply by a
    vmovupd     %ymm1, (%rdx)           # store back (unaligned-safe)
    addq        $32, %rdx               # advance by 4 doubles
    decq        %rcx
    jnz         .Lvec_loop

.Ltail:
    # %rdi = tail count = n & 3  (0..3 elements left at %rdx)
    andq        $3, %rdi
    jz          .Ldone

.Ltail_loop:
    movsd       (%rdx), %xmm1           # load one double
    mulsd       %xmm1? , %xmm1          # placeholder
.Ltail_loop_fix:
    mulsd       %xmm0, %xmm1            # multiply by a (low lane of xmm0 = a)
    movsd       %xmm1, (%rdx)
    addq        $8, %rdx                # advance by 1 double
    decq        %rdi
    jnz         .Ltail_loop

.Ldone:
    vzeroupper                          # clear upper YMM state
    ret

    .size   scal, .-scal

    # Mark no executable stack for readelf/ld
    .section .note.GNU-stack,"",@progbits
