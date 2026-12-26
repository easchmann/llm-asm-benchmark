        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4

/* void prefix_sum(long n, const long *a, long *out);
   SysV amd64: rdi = n, rsi = a, rdx = out.
   Algorithm: blocked scan, 4 x int64 per AVX2 vector.
     - inside a block the prefix is built with a byte-shift/add ladder,
     - ymm6 carries the running total T in all four lanes, so adding it
       to the block-prefix yields the absolute prefix sums.
     - up to 3 leftovers are finished with a scalar loop using rax = T.
   No callee-saved registers, no stack usage, no calls.               */

prefix_sum:
        testq   %rdi, %rdi
        jle     .Ldone                      /* n <= 0: nothing to do */

        movq    %rdi, %rcx
        shrq    $2, %rcx                    /* rcx = number of full 4-element blocks */
        movq    %rdi, %r8
        andq    $3, %r8                     /* r8  = number of trailing elements */

        vpxor   %ymm6, %ymm6, %ymm6         /* carry T = 0 (all four lanes) */

        testq   %rcx, %rcx
        je      .Ltail
        .p2align 4

.Lvec:                                      /* one block = a[4k .. 4k+3] */
        vmovdqu (%rsi), %ymm0               /* ymm0 = (x0,x1,x2,x3) */
        vpslldq $8, %ymm0, %ymm1            /* (0,x0,0,x2) */
        vpaddq  %ymm1, %ymm0, %ymm0         /* (x0, x0+x1, x2, x2+x3) */
        vpermq  $0x55, %ymm0, %ymm1         /* broadcast lane 1 = x0+x1 */
        vpaddq  %ymm1, %ymm0, %ymm2         /* add L to every lane */
        vpblendd $0xF0, %ymm2, %ymm0, %ymm0 /* low half from t, high from s:
                                               (x0, x0+x1, x0+x1+x2, x0+x1+x2+x3) */
        vpaddq  %ymm6, %ymm0, %ymm0         /* add carried total T */
        vmovdqu %ymm0, (%rdx)               /* out[4k .. 4k+3] = ... */
        vpermq  $0xFF, %ymm0, %ymm6         /* new carry: lane 3 = sum a[0..4k+3] */

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jne     .Lvec

.Ltail:
        vmovq   %xmm6, %rax                 /* rax = scalar running total T */
        testq   %r8, %r8
        je      .Ldone
        .p2align 4

.Ltail_loop:
        movq    (%rsi), %r9
        addq    %r9, %rax
        movq    %rax, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r8
        jne     .Ltail_loop

.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
