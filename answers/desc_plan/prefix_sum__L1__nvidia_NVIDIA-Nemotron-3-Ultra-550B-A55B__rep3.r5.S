/* prefix_sum.S - AVX2 inclusive prefix sum (scan) for int64_t arrays */
/* System V AMD64 ABI:  n in %rdi, a in %rsi, out in %rdx            */

.section .text
.balign 32
.globl  prefix_sum
.type   prefix_sum,@function

prefix_sum:
        /* ------------------------------------------------------------
         * Arguments (caller-saved, free to clobber)
         *   %rdi = n (count, guaranteed >= 1)
         *   %rsi = a (const long *)
         *   %rdx = out (long *)
         * ---------------------------------------------------------- */

        /* Vector loop counter = n / 4 (4 elements per 256-bit YMM) */
        mov     %rdi, %rcx
        shr     $2, %rcx                 # RCX = n >> 2

        /* Remainder counter = n % 4 */
        mov     %rdi, %r8
        and     $3, %r8                  # R8  = n & 3

        /* Running prefix sum (scalar) */
        xor     %rax, %rax               # RAX = 0

        /* ------------------------------------------------------------
         * Vector loop: process 4 elements per iteration (256-bit YMM)
         * ---------------------------------------------------------- */
        test    %rcx, %rcx
        jz      .Lsca_loop               # skip if n < 4

.Lvec_loop:
        /* Load 4 int64_t from input (unaligned) */
        vmovdqu (%rsi), %ymm0            # YMM0 = [a0, a1, a2, a3]

        /* ---- Intra-lane inclusive scan (128-bit lanes) ---- */
        vpsrldq $8, %ymm0, %ymm1         # YMM1 = [0, a0, 0, a2] (shift right 8 bytes per lane)
        vpaddq  %ymm1, %ymm0, %ymm0      # YMM0 = [a0, a0+a1, a2, a2+a3]

        /* ---- Cross-lane fix-up: add sum of lane 0 to lane 1 ---- */
        vextracti128 $1, %ymm0, %xmm1    # XMM1 = high lane [a2, a2+a3]
        vpextrq     $1, %xmm0, %r9       # R9   = a0+a1 (second qword of low lane)
        vpbroadcastq %r9, %xmm2          # XMM2 = [a0+a1, a0+a1]
        vpaddq       %xmm2, %xmm1, %xmm1 # XMM1 = [a2+sum, a2+a3+sum]
        vinserti128  $1, %xmm1, %ymm0, %ymm0  # Merge back -> full scanned vector

        /* Add running sum (in RAX) to all four elements */
        vpbroadcastq %rax, %ymm1
        vpaddq       %ymm1, %ymm0, %ymm0

        /* Store result */
        vmovdqu %ymm0, (%rdx)

        /* Update running sum = last element of stored vector (element 3) */
        vextracti128 $1, %ymm0, %xmm1    # XMM1 = high lane [elem2, elem3]
        vpextrq      $1, %xmm1, %rax     # RAX  = elem3 (new running sum)

        /* Advance pointers by 32 bytes (4 * 8) */
        add     $32, %rsi
        add     $32, %rdx

        dec     %rcx
        jnz     .Lvec_loop

        /* ------------------------------------------------------------
         * Scalar remainder loop: 0 to 3 elements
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
        jnz     .Lsca_loop

.Ldone:
        ret

.size prefix_sum, .-prefix_sum
