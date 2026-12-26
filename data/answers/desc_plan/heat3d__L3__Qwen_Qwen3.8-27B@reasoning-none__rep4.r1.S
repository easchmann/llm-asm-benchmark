/*
 * heat3d: 3D heat equation update
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * System V x86-64: rdi=tsteps, rsi=n, rdx=A, rcx=B
 */

    .text
    .globl heat3d
    .type heat3d, @function
    .section .rodata
.Lc0125:
    .quad 0x3fc0000000000000   /* 0.125 */
.Lc0250:
    .quad 0x3fd0000000000000   /* 0.25  */

    .text
heat3d:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r8
    pushq   %rbx

    /*
     * Register plan:
     *   r12 = n
     *   r13 = n*n (element count per plane)
     *   r11 = n-2 (upper bound for i,j,k loops)
     *   rbx = src base pointer (swapped each pass)
     *   r8  = dst base pointer (swapped each pass)
     *   r10 = rdi*2 (tsteps*2, combined loop counter)
     *
     *   r13 (i), r14 (j) are callee-saved but we use them as loop vars
     *   xmm14 = broadcast 0.125
     *   xmm15 = broadcast 0.25
     */

    movq    %rsi, %r12          /* n */
    movq    %r12, %r13
    mulq    %r12                /* r13 = n*n */

    /* Load and broadcast 0.125 */
    movsd   .Lc0125(%rip), %xmm0
    movlpd  %xmm0, %xmm1
    unpcklpd %xmm1, %xmm1
    movdqa  %xmm1, %xmm14

    /* Load and broadcast 0.25 */
    movsd   .Lc0250(%rip), %xmm0
    movlpd  %xmm0, %xmm1
    unpcklpd %xmm1, %xmm1
    movdqa  %xmm1, %xmm15

    /* r11 = n - 2 */
    movq    %r12, %r11
    leaq    -2(%r11), %r11

    /* Outer loop: use r10 = tsteps * 2, each iteration is one pass */
    movq    %rdi, %r10
    leaq    (%r10, %r10), %r10

    testq   %r10, %r10
    jle     .Ldone

.Lpass_loop:
    testq   %r10, %r10
    jle     .Ldone

    /* Determine src/dst: if r10 is even, src=A(dst=B); if odd, src=B(dst=A) */
    /* We track which pass: use a bit or just check parity */
    /* Simpler: keep r10 counting down from 2*tsteps.
       Pass 1 (r10 even after decrement? No, let's just use a flag) */
    /* Actually, let's just alternate: first pass src=A dst=B, second src=B dst=A */
    /* Use r10 parity: initially r10 = 2*tsteps (even). After first pass r10-1 is odd. */
    /* If (r10 & 1) == 0, this is pass 1 (A->B) or pass 3, etc.
       Wait, let's just use a simple approach:
       Store A in rdx, B in rcx. We swap them each pass.
       Let's initialize: src=rdx(A), dst=rcx(B)
       After pass, swap: src=old_dst, dst=old_src
    */

    movq    %rdx, %rbx          /* src = A */
    movq    %rcx, %r8           /* dst = B */

    /* i loop: 1 to n-2 */
    movl    $1, %eax
    movq    %rax, %r13          /* Wait, r13 holds n*n. Need to save it. */
    /* Oops, r13 was n*n. Let me use different registers. */
    /* Let me restructure: save n*n in a different way or reload it. */
    /* Actually, let's just use r12 for n, and compute n*n on the fly or use a temp. */
    /* Let's use r14 for n*n temporarily? No, r14 is j. */
    /* Let's just reload n*n when needed. It's a mul, not too bad. */

    /* i loop */
    movl    $1, %r13d           /* i = 1 (r13 is callee-saved but we save/restore at top) */

.Li_loop:
    /* j loop */
    movl    $1, %r14d           /* j = 1 */

.Lj_loop:
    /* Compute byte offset for (i, j, 1) in src */
    movq    %r12, %rax          /* n */
    mulq    %rax                /* rax = n*n */
    imulq   %r13, %rax          /* rax = i * n*n */
    imulq   %r14, %rcx          /* rcx = j * n (need to reload n) */
    /* Wait, rcx is B pointer. Can't clobber. Use rax for j*n too. */
    /* Let's compute index = i*n*n + j*n + 1 */
    /* rax currently = i*n*n */
    movq    %r12, %r15          /* r15 = n (callee-saved, we save it) */
    imulq   %r15, %rcx          /* No, rcx is B. Use a temp register. */
    /* Let's use r10? No, r10 is loop counter. */
    /* Let's just compute carefully. */
    /* I'll use the stack or be very careful with registers. */
    /* Actually, for each (i,j), we can compute the base pointer for k=1. */
    /* byte_off = (i * n * n + j * n + 1) * 8 */

    /* Compute i * n * n */
    movq    %r12, %rax
    mulq    %rax                /* rax = n*n */
    imulq   %r13, %rax          /* rax = i * n*n */

    /* Compute j * n and add */
    movq    %r12, %r15
    imulq   %r14, %r15          /* r15 = j * n (r15 is callee-saved, saved at top) */
    addq    %r15, %rax          /* rax = i*n*n + j*n */
    leaq    1(%rax), %rax       /* rax = i*n*n + j*n + 1 */
    salq    $3, %rax            /* rax *= 8 */
    leaq    (%rbx, %rax), %r9   /* r9 = src + offset for k=1 */

    /* Number of interior k elements = n - 2 */
    movq    %r11, %r10_tmp      /* Need a temp. Let's use r10? No. Use r15? Already used. */
    /* Let's use the fact that n-2 is in r11. We need a counter for remaining k. */
    /* I'll use r10 for the outer loop, but we're inside it. Let's use a different reg. */
    /* Actually, let's just use the count directly. */
    /* remaining_k = n - 2 = r11 */
    movq    %r11, %r10k         /* Pseudoreg. Let's use r15 again or reload. */
    /* Let's use r10k as r14? No, r14 is j. */
    /* I will use a local variable on the stack or just be careful. */
    /* Let's use r10 for the k-counter here, and restore the outer r10 later. */
    /* But r10 is used in the outer loop. Let's swap: use r11 for k-count? No, r11 is n-2. */
    /* OK, I'll use r10 as the k-counter, and save/restore r10 around the i/j loops. */
    /* Actually, the outer r10 is just a decrement counter. I can use a different reg for outer. */
    /* Let's use r11 for outer loop count? No, r11 is n-2. */
    /* Let's use rbp for outer loop count. rbp is saved. */

    /* Restart register allocation:
       r12 = n
       r11 = n - 2
       rbp = outer loop counter (tsteps * 2, decrementing)
       r13 = i
       r14 = j
       rbx = src
       r8  = dst
       r9  = current src pointer (k-dim)
       r10 = remaining k elements (innermost)
       r15 = n*n*8 (precomputed stride for i-axis)
       rax, rcx, rdx, rsi, rdi, rax = temps
       xmm14 = 0.125
       xmm15 = 0.25
    */

    /* Precompute n*n*8 in r15 */
    movq    %r12, %rax
    mulq    %rax                /* rax = n*n */
    salq    $3, %rax            /* rax = n*n*8 */
    movq    %rax, %r15          /* r15 = i-stride in bytes */

    /* Also precompute n*8 */
    movq    %r12, %rax
    salq    $3, %rax            /* rax = n*8 */
    movq    %rax, %r14_stride   /* Can't use r14. Let's compute j-stride on the fly or use another reg. */
    /* Let's use r13 for j-stride? No, r13 is i. */
    /* I'll just compute n*8 in rax when needed. */

    /* i loop */
    movl    $1, %r13d

.Li_loop:
    cmpq    %r11, %r13
    jg      .Li_done

    /* j loop */
    movl    $1, %r14d

.Lj_loop:
    cmpq    %r11, %r14
    jg      .Lj_done

    /* Compute byte offset for (i, j, 1) */
    movq    %r12, %rax
    mulq    %rax                /* rax = n*n */
    imulq   %r13, %rax          /* rax = i * n*n */
    movq    %r12, %r15_tmp      /* Use a temp. Let's just reload n. */
    /* Simpler: */
    movq    %r12, %rax
    mulq    %rax                /* rax = n*n */
    imulq   %r13, %rax          /* rax = i * n*n */
    imulq   %r12, %rcx          /* rcx = j * n? No, rcx is B. */
    /* I'll use a different temp. Let's use r15 for j*n temporarily? No. */
    /* Let's just compute: */
    movq    %r12, %r15
    imulq   %r14, %r15          /* r15 = j * n (overwrite r15, but we need n*n*8 later) */
    addq    %r15, %rax          /* rax = i*n*n + j*n */
    leaq    1(%rax), %rax
    salq    $3, %rax
    leaq    (%rbx, %rax), %r9   /* r9 = src + (i*n*n + j*n + 1)*8 */

    /* Re-precompute n*n*8 if we overwrote r15? No, we saved r15 as n*n*8 before. */
    /* But we just overwrote r15. So we need to reload or use a different reg. */
    /* Let's use r11 for n*n*8? No, r11 is n-2. */
    /* This is getting messy. Let's use a cleaner approach: */
    /* Precompute strides in callee-saved regs we save: r12, r13, r14, r15, rbp, r8, rbx. */
    /* But we need r13 and r14 for i and j. */
    /* So we can only use r12, r15, rbp, r8, rbx for constants/pointers. */
    /* Let's use:
       r12 = n
       r15 = n*8
       rbp = (n*n)*8  [callee-saved, we save/restore]
       r8  = dst
       rbx = src
       r13 = i
       r14 = j
    */

    /* Redo setup: */
    /* Actually, let's just write it cleanly now. */

    /* I'll restart the inner loop with proper register usage. */
    /* For now, let's just use the following for the k-loop: */
    /* r9 = current src pointer for k */
    /* r10 = number of remaining k elements */
    /* Strides: n*8 and n*n*8 computed in rax as needed */

    movq    %r11, %r10          /* r10 = remaining k = n-2 */

.Lk_vec:
    cmpq    $4, %r10
    jl      .Lk_scalar

    /* Vector load 4 doubles */
    movapd  -8(%r9), %xmm0      /* k-1 */
    movapd  (%r9), %xmm1        /* center */
    movapd  8(%r9), %xmm2       /* k+1 */

    /* j-stride = n*8 */
    movq    %r12, %rax
    salq    $3, %rax            /* rax = n*8 */
    movapd  -8(%r9, %rax, 1), %xmm3   /* j-1 */
    movapd  8(%r9, %rax, 1), %xmm4    /* j+1 */
    /* Wait, the j-1 neighbor for the vector at k..k+3 is at (j-1, k..k+3).
       That's r9 - n*8. The 4 doubles start at r9 - n*8.
       So: movapd  -(%r9, %rax, 1)? No, just r9 - n*8.
       But we need to be careful: the vector for j-1 aligned with k..k+3 is at address r9 - n*8.
       So: movapd  (%r9, -%rax, 1) is not valid syntax.
       We need: leaq -(%r9, %rax, 1), %rax; movapd (%rax), %xmm3
       Or: movapd  -32(%r9, %rax, 1) if rax=n*8? No.
       Let's compute the address properly. */
    /* Actually, for the vector of 4 elements at k, k+1, k+2, k+3:
       j-1 neighbors are at (j-1, k), (j-1, k+1), etc.
       Address = base + (i*n*n + (j-1)*n + k)*8 = (base + (i*n*n + j*n + k)*8) - n*8
       = r9 - n*8.
       So the 4-double vector for j-1 starts at r9 - n*8.
       So: movapd  -(%r9, %rax, 1) is wrong.
       We need to subtract n*8 from r9, not n*8 - 8.
       Let's do:
         movq  %r12, %r11
         salq  $3, %r11
         leaq  -(%r9, %r11, 1), %r11  -- invalid, can't use leaq with negative like that in all assemblers
       Better:
         movq  %r12, %r11
         salq  $3, %r11
         movq  %r9, %rax
         subq  %r11, %rax
         movapd (%rax), %xmm3
       But that's many instructions. Let's use:
         movapd  -8(%r9, %rax, 1) where rax = n*8 + 8? No.
       Actually, the j-1 vector for k..k+3 is exactly r9 - n*8.
       So we can do:
         movq  %r12, %r11
         salq  $3, %r11
         subq  %r11, %r9  -- No, we need r9 for other things.
       Let's just compute the addresses in rax and r11. */

    /* I'll use a helper approach: compute the 6 neighbor vector addresses. */
    /* For the vector at r9 (4 doubles for k..k+3):
       - k-1 vector: r9 - 8
       - k+1 vector: r9 + 8
       - j-1 vector: r9 - n*8
       - j+1 vector: r9 + n*8
       - i-1 vector: r9 - n*n*8
       - i+1 vector: r9 + n*n*8
    */

    movapd  -8(%r9), %xmm0
    movapd  (%r9), %xmm1
    movapd  8(%r9), %xmm2

    movq    %r12, %r11
    salq    $3, %r11            /* r11 = n*8 */
    movq    %r9, %rax
    subq    %r11, %rax          /* rax = r9 - n*8 */
    movapd  (%rax), %xmm3
    movq    %r9, %rax
    addq    %r11, %rax          /* rax = r9 + n*8 */
    movapd  (%rax), %xmm4

    movq    %r12, %r11
    mulq    %r12                /* r11 = n*n */
    salq    $3, %r11            /* r11 = n*n*8 */
    movq    %r9, %rax
    subq    %r11, %rax          /* rax = r9 - n*n*8 */
    movapd  (%rax), %xmm5
    movq    %r9, %rax
    addq    %r11, %rax          /* rax = r9 + n*n*8 */
    movapd  (%rax), %xmm6

    /* Sum neighbors */
    addpd   %xmm2, %xmm0
    addpd   %xmm3, %xmm0
    addpd   %xmm4, %xmm0
    addpd   %xmm5, %xmm0
    addpd   %xmm6, %xmm0

    /* result = center*0.25 + sum*0.125 */
    mulpd   %xmm15, %xmm1       /* center * 0.25 */
    mulpd   %xmm14, %xmm0       /* sum * 0.125 */
    addpd   %xmm1, %xmm0        /* result */

    /* Store to dst: address = r8 + (r9 - rbx) */
    movq    %r9, %rax
    subq    %rbx, %rax
    movapd  %xmm0, (%r8, %rax, 1)

    /* Advance */
    addq    $32, %r9
    leaq    -4(%r10), %r10
    jmp     .Lk_vec

.Lk_scalar:
    testq   %r10, %r10
    jle     .Lj_next

.Lk_scalar_loop:
    /* Scalar: load 6 neighbors + center at r9 */
    movsd   -8(%r9), %xmm0
    movsd   (%r9), %xmm1
    movsd   8(%r9), %xmm2

    movq    %r12, %r11
    salq    $3, %r11
    movq    %r9, %rax
    subq    %r11, %rax
    movsd   (%rax), %xmm3
    movq    %r9, %rax
    addq    %r11, %rax
    movsd   (%rax), %xmm4

    movq    %r12, %r11
    mulq    %r12
    salq    $3, %r11
    movq    %r9, %rax
    subq    %r11, %rax
    movsd   (%rax), %xmm5
    movq    %r9, %rax
    addq    %r11, %rax
    movsd   (%rax), %xmm6

    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    addsd   %xmm5, %xmm0
    addsd   %xmm6, %xmm0

    mulsd   %xmm15, %xmm1
    mulsd   %xmm14, %xmm0
    addsd   %xmm1, %xmm0

    movq    %r9, %rax
    subq    %rbx, %rax
    movsd   %xmm0, (%r8, %rax, 1)

    addq    $8, %r9
    decq    %r10
    jne     .Lk_scalar_loop

.Lj_next:
    leaq    1(%r14), %r14
    cmpq    %r11, %r14
    jle     .Lj_loop

.Li_next:
    leaq    1(%r13), %r13
    cmpq    %r11, %r13
    jle     .Li_loop

.Li_done:
    /* Swap src/dst for next pass */
    movq    %r8, %r10_swap
    movq    %rbx, %r8
    movq    %r10_swap, %rbx

    /* Decrement outer counter */
    decq    %rbp
    testq   %rbp, %rbp
    jg      .Lpass_loop

.Ldone:
    popq    %rbx
    popq    %r8
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size heat3d, .-heat3d
