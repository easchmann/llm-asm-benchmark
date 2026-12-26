        .text
        .p2align 4
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        /* System V: rdi = n, rsi = a, rdx = out (n >= 1) */

        vpxor   %ymm5, %ymm5, %ymm5          /* ymm5 = zero register            */
        vpxor   %ymm0, %ymm0, %ymm0          /* ymm0 = broadcast running total  */

        movq    %rdi, %rcx
        shrq    $2, %rcx                     /* blocks of 4 elements = n >> 2   */
        movq    %rdi, %r9
        andq    $3, %r9                      /* tail count = n & 3              */

        testq   %rcx, %rcx
        je      .Lscalar                     /* no full block: pure scalar      */

        .p2align 4
.Lvec_loop:
        vmovdqu (%rsi), %ymm1                /* x = a[i..i+3]                   */

        /* ---- block-local inclusive scan, step 1 (gap = 2 lanes) ---- */
        vpermq  $0x44, %ymm1, %ymm2          /* [x0,x1,x0,x1]                   */
        vpblendd $0x0F, %ymm5, %ymm2, %ymm2  /* [0 ,0 ,x0,x1]                   */
        vpaddq  %ymm2, %ymm1, %ymm1          /* [x0,x1,x0+x2,x1+x3]             */

        /* ---- block-local inclusive scan, step 2 (gap = 1 lane) ---- */
        vpermq  $0x90, %ymm1, %ymm2          /* [a0,a0,a1,a2]                   */
        vpblendd $0x03, %ymm5, %ymm2, %ymm2  /* [0 ,a0,a1,a2]                   */
        vpaddq  %ymm2, %ymm1, %ymm3          /* block-local prefix sums         */

        /* carry in the total of everything before this block */
        vpaddq  %ymm0, %ymm3, %ymm3
        vmovdqu %ymm3, (%rdx)                /* out[i..i+3]                     */

        /* new running total = lane 3 of ymm3, broadcast to all lanes */
        vpermq  $0xFF, %ymm3, %ymm0

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jne     .Lvec_loop

.Lscalar:
        vmovq   %xmm0, %rax                  /* running total so far            */

        testq   %r9, %r9
        je      .Ldone

        .p2align 4
.Ltail_loop:
        movq    (%rsi), %r8                  /* x = a[i]                        */
        addq    %rax, %r8                    /* + running total                 */
        movq    %r8, (%rdx)                  /* out[i] = ...                    */
        movq    %r8, %rax                    /* new running total               */
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r9
        jne     .Ltail_loop

.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
