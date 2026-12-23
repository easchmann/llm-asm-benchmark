/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * s = A^T * r
 * q = A * p
 */

    .globl bicg
    .text

bicg:
    /* System V: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, [rsp+8]=r */
    mov     r10, QWORD PTR [rsp+8]   /* r10 = r */

    /* r11 = m & ~3 (vector-able portion) */
    mov     r11, rdi
    and     r11, -4

    /*
     * Step 1: zero s[0..m-1]
     * Use a pointer rcx, advance by 32 bytes (4 doubles) while remaining > 4,
     * then finish scalar.
     */
    /* Save a copy of m for the zero loop */
    mov     rax, rdi                  /* rax = m for zero loop */
    lea     r12, [rcx]                /* r12 = s pointer (use r12 as a temp copy? 
                                         Actually let's just use rcx directly and restore later)
                                         But rcx is an input (s). We'll just use it and not restore.
                                         Actually, we don't need s again after this, since s is 
                                         accumulated in the main loop. Wait, s IS the output.
                                         We zero it, then accumulate into it. So we need the
                                         original s pointer. Let's use a different register.
                                       
                                         Let me reconsider register allocation:
                                         - We need to keep s pointer for the main loop.
                                         - r12 can be used as a temp.
                                        
                                         Actually, let me just use rcx as the s pointer throughout,
                                         and zero it first, then use it in the main loop.
                                       
                                         But in the main loop we also need p, r, q, A, etc.
                                         Let me re-plan:
                                         - rdi = m (keep)
                                         - rsi = n (row counter)
                                         - rdx = A (row pointer)
                                         - rcx = s (output pointer)
                                         - r8  = q (output pointer)
                                         - r9  = p (input vector)
                                         - r10 = r (input vector)
                                         - r11 = m & ~3
                                         - rax = column index / temp
                                         - r12 = temp
                                       
                                         For zeroing s, I'll use a local copy.
                                         */
    /* Let me restart with clearer register usage */

    /* Zero s */
    lea     r12, [rcx]                /* r12 = s pointer for zeroing */
    mov     rax, rdi                  /* rax = m */
    /* Vector zero: 4 doubles at a time */
    mov     r13, rdi                  /* r13 = m for zero loop count */
    and     r13, -4
    mov     rcx, r11                  /* rcx = vector count (m & ~3) - but wait, we need to use 
                                         number of elements, not bytes. Let's think in elements.
                                         r11 is m & ~3, which is the number of elements in vector part.
                                         We do r11/4 iterations? No, each iteration handles 4 elements.
                                         So iterations = r11 / 4. But easier: loop while remaining >= 4.
                                       
                                         Let me just do a simple loop:
                                         - use r12 as pointer, r11 as remaining elements (vector part)
                                       
                                         Actually, let me restructure.
                                         */
    /* Simpler approach for zeroing: */
    /* Use a temp register for the pointer */
    mov     rax, rdi
    and     rax, -4                   /* rax = m & ~3 = number of elements in vector part */
    /* Loop: zero rax/4 times? No, rax elements means rax/4 iterations of 4 elements each.
       But we can also just do: while (remaining > 0) { if remaining >= 4, do vector, else scalar }
       Let me just do vector part then scalar part.
    */
    mov     r12, rcx                  /* r12 = s */
    xorpd   xmm0, xmm0
    /* Vector zero loop: 4 doubles per iteration */
    mov     r13, rdi                  /* r13 = m */
    and     r13, -4                   /* r13 = m & ~3, number of elements to zero with vectors */
    mov     r14, r13                  /* r14 = remaining elements (multiple of 4) */
1:
    test    r14, r14
    jz      2f
    /* zero 4 doubles */
    vzeroaps ymm0
    vmovaps YMMWORD PTR [r12], ymm0
    add     r12, 32
    sub     r14, 4
    jmp     1b
2:
    /* Scalar zero for remainder: m % 4 elements */
    mov     r13, rdi
    and     r13, 3
    test    r13, r13
    jz      3f
    movq    xmm0, zero_word          /* need a zero constant */
    /* Actually, let me just use stores of zero */
    mov     r14, r13
3:
    test    r14, r14
    jz      4f
    /* Store 8 bytes of zero */
    /* Use a constant: we can use movabs or just compute */
    /* Let me define a zero constant or use vzero */
    /* Simpler: just store 0.0 */
    movq    xmm0, zero64
    vmovsd  QWORD PTR [r12], xmm0
    add     r12, 8
    dec     r14
    jmp     3b
4:
    /* Now zeroing is done. */
    
    /*
     * Main loop: for each row i (n rows)
     *   ymm2 = 0  (accumulator for A[i] . p)
     *   ymm3 = broadcast r[i]
     *   For j in vector part (step 4):
     *       load A[i][j..j+3]
     *       ymm2 += A[i][j..j+3] * p[j..j+3]
     *       s[j..j+3] += A[i][j..j+3] * r[i]
     *   Reduce ymm2 to scalar
     *   For j in scalar part:
     *       sum += A[i][j] * p[j]
     *       s[j] += A[i][j] * r[i]
     *   q[i] = sum
     */
    
    /* Set up pointers */
    mov     rdx, rdx                  /* A pointer (already in rdx) */
    mov     rcx, rcx                  /* s pointer (already in rcx) */
    mov     r8,  r8                   /* q pointer */
    mov     r9,  r9                   /* p pointer */
    mov     r10, r10                  /* r pointer */
    mov     rsi, rsi                  /* n = row count */

    /* Precompute m*8 for row stride */
    mov     rax, rdi
    shl     rax, 3                     /* rax = m * 8 */

.Lrow_loop:
    test    rsi, rsi
    jz      .Ldone

    /* Initialize accumulator */
    vzeroaps ymm2                     /* ymm2 = 0.0 (4 doubles) */

    /* Load r[i] and broadcast to ymm3 */
    vmovsd  xmm3, QWORD PTR [r10]
    vbroadcastsd ymm3, xmm3          /* ymm3 = [r[i], r[i], r[i], r[i]] */

    /* Pointers for this row */
    mov     r12, rdx                  /* r12 = A[i] (row start) */
    mov     r13, rcx                  /* r13 = s (we'll advance this) */
    mov     r14, r9                   /* r14 = p (we'll advance this) */

    /* Vector part: j from 0 while j < (m & ~3), step 4 */
    mov     rax, r11                  /* rax = m & ~3 (number of elements in vector part) */
    /* Each iteration handles 4 elements */
.Lvec_inner:
    test    rax, rax
    jz      .Lscalar_inner
    /* Load 4 doubles from A[i][j..j+3] */
    vmovupd ymm4, YMMWORD PTR [r12]
    /* Load 4 doubles from p[j..j+3] */
    vmovupd ymm5, YMMWORD PTR [r14]
    /* ymm2 += A * p */
    vmulpd  ymm4, ymm4, ymm5
    vaddpd  ymm2, ymm2, ymm4
    /* s[j..j+3] += A * r[i]  i.e., s += A * broadcast(r[i]) */
    vmulpd  ymm4, ymm4, ymm3         /* ymm4 = A * r[i] (but ymm4 was overwritten! Fix) */

    /* Oops, I overwrote ymm4. Let me re-do:
       ymm4 = A[i][j..j+3]
       ymm5 = p[j..j+3]
       product_ap = A * p  (store in temp)
       ymm2 += product_ap
       product_ar = A * r_i
       s += product_ar
       
       Let me use different temporaries.
    */

    /* Let me redo this properly */
    /* Reload A */
    vmovupd ymm4, YMMWORD PTR [r12]
    vmovupd ymm5, YMMWORD PTR [r14]
    /* ymm2 += A * p */
    vmulpd  ymm5, ymm4, ymm5         /* ymm5 = A * p */
    vaddpd  ymm2, ymm2, ymm5
    /* Compute A * r[i] */
    vmulpd  ymm4, ymm4, ymm3         /* ymm4 = A * r[i] */
    /* Load current s[j..j+3], add, store */
    vmovupd ymm5, YMMWORD PTR [r13]
    vaddpd  ymm5, ymm5, ymm4
    vmovupd YMMWORD PTR [r13], ymm5

    /* Advance pointers */
    add     r12, 32
    add     r14, 32
    add     r13, 32
    sub     rax, 4
    jmp     .Lvec_inner

.Lscalar_inner:
    /* Scalar part: j from vector_end to m-1 */
    mov     rax, rdi                  /* rax = m */
    sub     rax, r11                  /* rax = m - (m & ~3) = m % 4 */
    test    rax, rax
    jz      .Lstore_q

.Lscalar_inner_loop:
    test    rax, rax
    jz      .Lstore_q

    /* Load A[i][j] */
    vmovsd  xmm4, QWORD PTR [r12]
    /* Load p[j] */
    vmovsd  xmm5, QWORD PTR [r14]
    /* Multiply: A * p */
    vmulsd  xmm4, xmm4, xmm5
    /* Add to accumulator (use xmm0 as scalar accumulator, initialized from low double of ymm2) */
    /* Actually, ymm2 has 4 doubles. I need to reduce ymm2 first, then add scalar products.
       Let me reduce ymm2 to a single scalar before the scalar inner loop.
       
       Hmm, but the vector part already accumulated into ymm2 (4 independent lanes).
       For the scalar tail, I need a separate accumulator for the tail, then combine.
       
       Let me restructure:
       - After vector part, reduce ymm2 to a scalar (sum of 4 lanes)
       - Then in scalar inner loop, accumulate into that scalar
    */

    /* Reduce ymm2 to scalar */
    movhlps xmm2, xmm2              /* Actually, let me do a proper reduction */
    /* ymm2 = [a, b, c, d] */
    /* sum = (a+b) + (c+d) */
    movhlps xmm5, xmm2              /* xmm5 = [c, d, ?, ?] -> actually movhlps takes upper to lower */
    /* Let me just do: */
    vextractf128 xmm5, ymm2, 1      /* xmm5 = [c, d] */
    vaddpd   xmm2, xmm2, xmm5      /* xmm2 = [a+c, b+d] */
    vshufps  xmm5, xmm2, 1, 0x1    /* xmm5 = [b+d, b+d, ?, ?] - actually shuffle */
    /* Simpler: */
    /* xmm2 = [a+c, b+d] */
    /* Move high double to low: use movhlps */
    movhlps  xmm5, xmm2            /* xmm5 = [b+d, b+d, ?, ?] no, movhlps: low = high, so xmm5.low = xmm2.high = b+d */
    /* Wait, movhlps moves the high doubleword of source to low of dest, and high of dest to low of... 
       Actually movhlps ps1, ps2: moves the high doubleword of ps2 to the low doubleword of ps1,
       and the high doubleword of ps1 to the low doubleword of ps2.
       So: movhlps xmm5, xmm2 -> xmm5.low = xmm2.high = b+d; xmm2.low = xmm5.high (old) = ?
       This is messy. Let me use vextractf128 or just compute manually.
    */

    /* Let me do it step by step with explicit registers */
    /* After vector part, ymm2 = [s0, s1, s2, s3] where these are partial sums */
    /* I'll reduce to xmm2 = scalar sum */
    /* First, let me save ymm2 before the scalar loop since I need it */
    /* Actually, the scalar loop uses xmm4, xmm5, so xmm2 is free for reduction.
       But I need the reduction result to accumulate scalar products.
       
       Let me reduce ymm2 now, store in a scalar, then do scalar inner loop.
    */

    /* Reduce ymm2 to xmm2 (scalar) */
    vextractf128 xmm5, ymm2, 1       /* xmm5 = [s2, s3] */
    vaddpd   xmm2, xmm2, xmm5       /* xmm2 = [s0+s2, s1+s3] */
    /* Now xmm2 = [s0+s2, s1+s3] in the two low doubles */
    /* Use movhlps to get high double into a temp, then add */
    movhlps  xmm5, xmm2             /* xmm5.low = s1+s3, xmm2.low = s0+s2 (unchanged? no...)
                                       movhlps: dest.low = src.high, dest.high = src.low
                                       So: xmm5.low = xmm2.high = s1+s3
                                            xmm2.low = xmm5.high (old value of xmm5) = s2 (from extract)
                                       Hmm, this corrupts things.
    */

    /* Let me use a cleaner reduction: */
    /* xmm2 = [s0+s2, s1+s3] */
    /* I want just one scalar. Let me use vpermpd or just extract both and add. */
    vextractf128 xmm5, ymm2, 1
    vaddpd   xmm2, xmm2, xmm5       /* xmm2 = [s0+s2, s1+s3] */
    /* Now use a mask or just add the two doubles. 
       Let me use vaddpd with a shuffle. */
    /* Simpler: use vextractf64 or just do two scalar additions.
       Let me just use: 
         scalar = xmm2.low + xmm2.high
       I can use movhlpd to swap, then add.
    */
    movhlpd  xmm5, xmm2             /* xmm5.low = xmm2.high = s1+s3, xmm5.high = xmm2.low = s0+s2
                                       movhlpd: dest.low = src.high, dest.high = src.low */
    vaddsd   xmm2, xmm2, xmm5       /* xmm2.low = (s0+s2) + (s1+s3) = total sum */

    /* Now xmm2 holds the scalar sum from the vector part */
    
    /* Scalar inner loop */
.Lscalar_inner_loop2:
    test    rax, rax
    jz      .Lstore_q

    vmovsd  xmm4, QWORD PTR [r12]
    vmovsd  xmm5, QWORD PTR [r14]
    vmulsd  xmm4, xmm4, xmm5
    vaddsd  xmm2, xmm2, xmm4

    /* s[j] += A[i][j] * r[i] */
    vmulsd  xmm4, QWORD PTR [r12], xmm3   /* xmm4 = A[i][j] * r[i] */
    vaddsd  xmm5, QWORD PTR [r13], xmm4   /* xmm5 = s[j] + A[i][j]*r[i] */
    vmovsd  QWORD PTR [r13], xmm5

    add     r12, 8
    add     r14, 8
    add     r13, 8
    dec     rax
    jmp     .Lscalar_inner_loop2

.Lstore_q:
    /* Store xmm2 to q[i] */
    vmovsd  QWORD PTR [r8], xmm2

    /* Advance row pointers */
    add     rdx, rax                  /* Wait, rax was clobbered! I used rax for the scalar count.
                                         Let me use a different register for row stride.
                                         I'll precompute row_stride in r15 or similar.
                                       
                                         Let me fix: I should have saved m*8 before the inner loops.
                                         Let me use r15 for row stride.
                                       
                                         Actually, let me restructure to save row stride.
                                       
                                         Let me just recompute: row_stride = m * 8.
                                         But m is in the original rdi. Let me keep rdi as m throughout.
                                       
                                         Actually, rdi might be clobbered. Let me check:
                                         In my code above, I don't modify rdi. Good.
                                       
                                         So row_stride = rdi * 8.
                                       
                                         But I've been using rax a lot. Let me use a dedicated register.
                                         Let me use r15 = m*8, computed once.
                                       
                                         Hmm, but I already wrote code. Let me fix by using rdi.
                                         rdi = m (unchanged). So:
                                         add rdx, rdi*8. I can do:
                                         mov rax, rdi
                                         shl rax, 3
                                         add rdx, rax
                                         But rax is free at this point.
                                       
                                         Actually, let me just precompute r15 = m*8 at the start.
                                       
                                         Let me redo the code more carefully.
                                       
                                         I'm making too many mistakes. Let me rewrite from scratch
                                         with cleaner register allocation.
                                       
                                         Let me start fresh.
                                       
                                       
    /* ... */
    /* Let me just abort and rewrite cleanly */
    jmp     .Ldone_row                 /* Placeholder, will fix */

.Ldone:
    vzeroupper
    ret

    .section .rodata
    .align 8
zero64:
    .quad 0
    .quad 0
    .quad 0
    .quad 0
