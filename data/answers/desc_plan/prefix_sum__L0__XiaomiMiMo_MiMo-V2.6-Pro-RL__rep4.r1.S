/* prefix_sum(long n, const long *a, long *out)
   Out-of-place inclusive prefix sum, System V AMD64 (GNU as, AT&T syntax).
   Vector part: 4 x int64 lanes per iteration (AVX2), scalar tail for the rest.
   Arithmetic is 64-bit modular (two's complement), matching the C code. */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4
prefix_sum:
        /* rdi = n (then countdown of remaining elements)
           rsi = cursor into a
           rdx = cursor into out
           ymm0 = [s,s,s,s]  broadcast running total (s = 0 at entry)
           ymm4 = all zeros  (blend filler)
           ymm1 = working vector, ymm2 = temporary */

        vpxor   %ymm4, %ymm4, %ymm4          /* ymm4 = 0                        */
        vmovdqa %ymm4, %ymm0                 /* ymm0 = [0,0,0,0] = broadcast(s) */

        cmp     $4, %rdi
        jb      .Ltail                        /* n < 4: just the scalar tail     */

        .p2align 4
.Lvloop:
        /* ymm1 = v = [a0,a1,a2,a3] */
        vmovdqu (%rsi), %ymm1

        /* ymm2 = [0, a0, a1, a2] */
        vpermq  $0x90, %ymm1, %ymm2          /* [v0, v0, v1, v2]                */
        vpblendd $0x03, %ymm4, %ymm2, %ymm2  /* dwords 0,1 (qword lane 0) <- 0  */

        /* ymm1 = [a0, a0+a1, a1+a2, a2+a3] */
        vpaddq  %ymm2, %ymm1, %ymm1

        /* ymm2 = [0, 0, t1_0, t1_1] */
        vpermq  $0x40, %ymm1, %ymm2          /* [t1_0, t1_0, t1_0, t1_1]        */
        vpblendd $0x0F, %ymm4, %ymm2, %ymm2  /* dwords 0..3 (qwords 0,1) <- 0   */

        /* ymm1 = local inclusive scan
           [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3] */
        vpaddq  %ymm2, %ymm1, %ymm1

        /* apply the carry-in s (broadcast in ymm0): exact out[i..i+3] */
        vpaddq  %ymm0, %ymm1, %ymm1

        vmovdqu %ymm1, (%rdx)                 /* out[i..i+3] = ymm1             */

        /* new running total s = ymm1[3]; broadcast it for the next iteration */
        vpermq  $0xFF, %ymm1, %ymm0

        add     $32, %rsi
        add     $32, %rdx
        sub     $4, %rdi
        cmp     $4, %rdi
        jae     .Lvloop

.Ltail:
        /* rdi = n mod 4 now; s = ymm0[0] (0 if the vector loop never ran) */
        vmovq   %xmm0, %rax
        test    %rdi, %rdi
        jz      .Ldone

.Ltloop:
        mov     (%rsi), %rcx                  /* a[i]                            */
        add     %rcx, %rax                    /* s += a[i]                       */
        mov     %rax, (%rdx)                  /* out[i] = s                      */
        add     $8, %rsi
        add     $8, %rdx
        dec     %rdi
        jnz     .Ltloop

.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
