/* prefix_sum.S - SSE2 inclusive prefix sum (scan) for int64_t arrays */
/* System V AMD64 ABI:  n in %rdi, a in %rsi, out in %rdx            */

.section .text
.balign 32
.globl  prefix_sum
.type   prefix_sum,@function

prefix_sum:
        /* ------------------------------------------------------------
         * Argument registers (caller-saved, free to clobber)
         *   %rdi = n (count, guaranteed >= 1)
         *   %rsi = a (const long *)
         *   %rdx = out (long *)
         * ---------------------------------------------------------- */

        /* Vector loop counter = n / 2 (2 elements per 128-bit XMM) */
        mov     %rdi, %rcx
        shr     $1, %rcx                 # RCX = n >> 1

        /* Remainder counter = n % 2 */
        mov     %rdi, %r8
        and     $1, %r8                  # R8  = n & 1

        /* Running prefix sum held in XMM2 as [run, run] (broadcast) */
        xorpd   %xmm2, %xmm2             # XMM2 = 0

        /* ------------------------------------------------------------
         * Vector loop: process 2 elements per iteration (128-bit XMM)
         * ---------------------------------------------------------- */
        test    %rcx, %rcx
        jz      .Lsca_transition         # skip if n < 2

.Lvec_loop:
        /* Load 2 int64_t from input (unaligned) */
        movdqu  (%rsi), %xmm0            # XMM0 = [a0, a1]

        /* ---- Inclusive scan inside the 2-element vector ---- */
        movdqa  %xmm0, %xmm1             # copy
        psrldq  $8, %xmm1                # XMM1 = [0, a0] (shift right 8 bytes)
        paddq   %xmm1, %xmm0             # XMM0 = [a0, a0+a1]

        /* Add running sum (broadcast in XMM2) to both elements */
        paddq   %xmm2, %xmm0             # XMM0 += [run, run]

        /* Store result */
        movdqu  %xmm0, (%rdx)

        /* Update running sum vector = last element of stored vector, broadcast */
        movdqa  %xmm0, %xmm2             # copy result
        psrldq  $8, %xmm2                # XMM2 = [0, new_run]
        punpcklqdq %xmm2, %xmm2          # XMM2 = [new_run, new_run]

        /* Advance pointers by 16 bytes (2 * 8) */
        add     $16, %rsi
        add     $16, %rdx

        dec     %rcx
        jnz     .Lvec_loop

        /* ------------------------------------------------------------
         * Transition: extract scalar running sum for remainder loop
         * ---------------------------------------------------------- */
.Lsca_transition:
        movq    %xmm2, %rax              # RAX = low 64 bits = running sum

        /* ------------------------------------------------------------
         * Scalar remainder loop: 0 or 1 element
         * ---------------------------------------------------------- */
.Lsca_loop:
        test    %r8, %r8
        jz      .Ldone

        mov     (%rsi), %r9              # load a[i]
        add     %r9, %rax                # running sum += a[i]
        mov     %rax, (%rdx)             # store prefix sum
        add     $8, %rsi
        add     $8, %rdx
        dec     %r8
        jnz     .Lsca_loop               # runs at most once

.Ldone:
        ret

.size prefix_sum, .-prefix_sum
