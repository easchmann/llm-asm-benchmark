# void scal(long n, double a, double *x)
# x[i] *= a for i in [0, n)
#
# System V AMD64 ABI: n in %rdi, a in %xmm0, x in %rdx
#
# Strategy:
#   - Broadcast the scalar a into a full YMM register (AVX).
#   - Process 4 doubles at a time with 256-bit AVX (vmulpd).
#   - Handle the remainder (n % 4, 0..3 elements) with a simple
#     scalar SSE2 loop (movsd / mulsd), which is safe on any
#     x86-64 machine.
#
# Callee-saved registers used: none (no xmm6 needed anymore).
# No calls to other functions.

    .text
    .globl  scal
    .type   scal, @function

scal:
    # %rdi = n  (n >= 1)
    # %xmm0 = a (scalar)
    # %rdx = x  (pointer to output/input vector)

    # Broadcast a into all lanes of %ymm0: %ymm0 = [a a a a]
    # (vbroadcastsd with an XMM source is an AVX instruction and
    #  copies the low double of the source into every lane.)
    vbroadcastsd %xmm0, %ymm0

    # Compute the counts:
    #   %rcx = number of full 4-element blocks   = n >> 2
    #   %rax = number of remaining elements      = n & 3
    movq        %rdi, %rax
    andq        $3, %rax                # %rax = tail count (0..3)
    movq        %rdi, %rcx
    shrq        $2, %rcx                # %rcx = block count
    testq       %rcx, %rcx
    jz          .Ltail                  # no full blocks, go to tail

.Lvec_loop:
    vmulpd      (%rdx), %ymm0, %ymm1    # 4 doubles *= a
    vmovupd     %ymm1, (%rdx)
    addq        $32, %rdx               # advance by 4 doubles
    decq        %rcx
    jnz         .Lvec_loop

.Ltail:
    testq       %rax, %rax
    jz          .Ldone

.Ltail_loop:
    movsd       (%rdx), %xmm1           # load one double
    mulsd       %xmm0, %xmm1            # multiply by a (low lane of xmm0 = a)
    movsd       %xmm1, (%rdx)
    addq        $8, %rdx                # advance by 1 double
    decq        %rax
    jnz         .Ltail_loop

.Ldone:
    vzeroupper                          # clear upper YMM state
    ret

    .size   scal, .-scal

    # Mark no executable stack for readelf/ld
    .section .note.GNU-stack,"",@progbits
