# =============================================================================
# void scal(long n, double a, double *x)
#
#   In place:  x[i] *= a   for 0 <= i < n
#
# System V AMD64 (Linux) argument registers:
#   %rdi  = n     (INTEGER class -> first integer register)
#   %xmm0 = a     (SSE class     -> first xmm register)
#   %rsi  = x     (INTEGER class -> next integer register after %rdi;
#                  integer and SSE registers are counted separately!)
#
# Uses AVX/AVX2 only (no AVX-512). No calls, no stack frame.
# =============================================================================
        .text
        .p2align 4
        .globl  scal
        .type   scal, @function
scal:
        # Broadcast the multiplier.
        vmovddup    %xmm0, %xmm1      # %xmm1 = { a, a }        (AVX)
        vbroadcastsd %xmm0, %ymm0     # %ymm0 = { a, a, a, a }  (AVX2)

        testq       %rdi, %rdi        # n <= 0 -> nothing to do
        jle         .Ldone

        # -------------------------------------------------------------
        # Scalar strip loop: advance %rsi to a 32-byte boundary.
        # x is 8-byte aligned (it is a double*), so at most 3 iterations.
        # -------------------------------------------------------------
.Lalign:
        testq       %rdi, %rdi        # out of elements?
        je          .Ldone
        testl       $31, %esi         # (x % 32) == 0 ?
        je          .Lvec4
        vmulsd      (%rsi), %xmm1, %xmm2
        vmovsd      %xmm2, (%rsi)
        addq        $8, %rsi
        subq        $1, %rdi
        jmp         .Lalign

        # -------------------------------------------------------------
        # Main loop: 4 doubles per iteration (32-byte aligned accesses).
        # -------------------------------------------------------------
        .p2align 4
.Lvec4:
        cmpq        $4, %rdi
        jb          .Lvec2
        vmovapd     (%rsi), %ymm2     # aligned 32-byte load
        vmulpd      %ymm0, %ymm2, %ymm2
        vmovapd     %ymm2, (%rsi)     # aligned 32-byte store
        addq        $32, %rsi
        subq        $4, %rdi
        jmp         .Lvec4

        # -------------------------------------------------------------
        # Tail: 2 doubles.
        # -------------------------------------------------------------
.Lvec2:
        cmpq        $2, %rdi
        jb          .Lvec1
        vmovupd     (%rsi), %xmm2
        vmulpd      %xmm1, %xmm2, %xmm2
        vmovupd     %xmm2, (%rsi)
        addq        $16, %rsi
        subq        $2, %rdi

        # -------------------------------------------------------------
        # Tail: 1 double.
        # -------------------------------------------------------------
.Lvec1:
        testq       %rdi, %rdi
        je          .Ldone
        vmulsd      (%rsi), %xmm1, %xmm2
        vmovsd      %xmm2, (%rsi)

.Ldone:
        vzeroupper                    # avoid AVX/SSE transition penalty
        ret
        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
