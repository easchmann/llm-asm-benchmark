/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * x86-64 Linux, System V ABI, AT&T syntax.
 */

    .globl trmv
    .type  trmv, @function

trmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13      /* r13 = n */
    movq    %rsi, %rbx      /* rbx = L base */
    movq    %rdx, %r12      /* r12 = x base */
    movq    %rcx, %r14      /* r14 = y base */
    imulq   $8, %r13, %r15  /* r15 = n * 8 */

    movq    $0, %rax        /* rax = i */

.Louter:
    cmpq    %r13, %rax
    jge     .Lend

    /* i = rax, m = i + 1 */
    leaq    1(%rax), %rcx   /* rcx = m */

    /* Vector accumulator = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Pointers for inner loop */
    movq    %r12, %rdx      /* rdx -> x[0] */
    leaq    (%rbx, %rax, 8), %rsi  /* rsi -> L[i*n] ... wait, rbx is L base, need L + i*n */
    /* Actually: L[i*n] = L_base + i * n * 8 = rbx + i * r15 */
    movq    %rbx, %rsi
    imulq   %rax, %r15, %r11  /* Hmm, can't use r11 easily. Let me use lea or compute differently. */

    /* Better: maintain a running pointer for L rows */
    /* Let me use r10 as the L row pointer (scratch, caller-saved) */

    /* Redo: use r10 for current L row start */
    /* At start of outer loop, L row = L + i*n*8 */
    /* We can compute: rsi = rbx + i * r15, but i*r15 requires 64-bit mul. */
    /* Since r15 = n*8 and i < n, i*r15 fits. Use imulq. */

    imulq   %r15, %rax, %r10   /* r10 = L + i * n * 8 */

    /* Inner loop: j from 0 to i, m elements total */
    /* Vector part: while m >= 4 */
    cmpl    $4, %rcx
    jl      .Lscalar

.Lvec:
    vloadupd  0(%rdx), %ymm1    /* x[j..j+3] */
    vloadupd  0(%r10), %ymm2    /* L[j..j+3] */
    vmulpd    %ymm1, %ymm2, %ymm1
    vaddpd    %ymm1, %ymm0, %ymm0
    addq      $32, %rdx
    addq      $32, %r10
    subq      $4, %rcx
    cmpl      $4, %rcx
    jge       .Lvec

.Lscalar:
    /* Scalar remainder: rcx = 0..3 elements left */
    cmpl      $0, %rcx
    je        .Lhsum
.Lscl:
    movq      (%rdx), %xmm1     /* x[j] */
    movq      (%r10), %xmm2     /* L[j] */
    vmulpd    %xmm1, %xmm2, %xmm1
    vaddpd    %xmm1, %xmm0, %xmm0
    addq      $8, %rdx
    addq      $8, %r10
    subq      $1, %rcx
    cmpl      $0, %rcx
    jg        .Lscl

.Lhsum:
    /* Horizontal sum of ymm0: (x0+x1)+(x2+x3) */
    vextractf128  $1, %ymm0, %xmm1   /* xmm1 = [x2, x3] */
    vaddpd        %xmm1, %xmm0, %xmm0 /* xmm0 = [x0+x2, x1+x3] */
    /* Now add the two doubles in xmm0 */
    movlhps   %xmm0, %xmm1          /* xmm1 = [x0+x2, x0+x2] */
    vaddpd    %xmm0, %xmm1, %xmm1   /* xmm1 = [2*(x0+x2), (x1+x3)+(x0+x2)] */
    /* Hmm, that's not right. Let me use a different approach: */
    /* After vaddpd: xmm0 = [s1, s2] where s1=x0+x2, s2=x1+x3 */
    /* We want s1+s2. Use: movlhps xmm0, xmm1 -> xmm1 = [s1, s1]; vaddpd xmm0, xmm1 -> [s1+s1, s1+s2] */
    /* Actually simpler: use shufpd to put both in same lane, or just add with a copy. */

    /* Cleaner: use vpshufd? No, for double use a simple approach: */
    /* Let me just do: add the lower and upper double explicitly */
    /* Extract lower double to scalar, extract upper, add */
    /* Or use: vextractf128 approach differently */

    /* Simpler horizontal sum for 2 doubles in xmm0: */
    /* xmm0 = [a, b], want a+b */
    /* movlhps xmm0, xmm1 gives xmm1 = [a, a] */
    /* vaddpd xmm0, xmm1 gives [2a, a+b] in xmm1? No: vaddpd adds elementwise: xmm1[i] += xmm0[i] */
    /* So xmm1 = [a+a, a+b] = [2a, a+b]. Then take upper: extract or use movhlps */

    /* Let me just use a straightforward scalar extraction: */
    /* Store xmm0 to stack, add the two doubles scalar? Too slow. */
    /* Alternative: use vextractf128 from the original ymm0 before the first add. */

    /* Let me redo the horizontal sum cleanly: */
    /* ymm0 = [x0, x1, x2, x3] */
    /* Step 1: upper = vextractf128(1, ymm0) -> [x2, x3] */
    /* Step 2: sum_low = x0+x1 (lower of ymm0 after pairwise?), no. */
    /* Standard approach: */
    /*   t1 = vextractf128(1, ymm0)   /* [x2, x3] */
    /*   t2 = vaddpd(t1, xmm0)       /* [x0+x2, x1+x3] */
    /*   t3 = movlhps(t2, t2)        /* [x0+x2, x0+x2] */
    /*   t4 = vaddpd(t3, t2)         /* [2*(x0+x2), (x1+x3)+(x0+x2)] */
    /*   result = upper double of t4 = (x1+x3)+(x0+x2) = x0+x1+x2+x3 */
    /* So extract the upper double from t4. */

    /* But I already clobbered things. Let me restart the hsum section properly. */

    /* I'll use a dedicated register sequence: */
    /* At .Lhsum, ymm0 contains the 4 partial sums. */
    vextractf128  $1, %ymm0, %xmm1    /* xmm1 = [x2, x3] */
    vaddpd        %xmm1, %xmm0, %xmm0 /* xmm0 = [x0+x2, x1+x3] */
    movlhps       %xmm0, %xmm1        /* xmm1 = [x0+x2, x0+x2] */
    vaddpd        %xmm1, %xmm0, %xmm0 /* xmm0 = [2*(x0+x2), (x0+x2)+(x1+x3)] */
    movhlps       %xmm0, %xmm1        /* xmm1 = [(x0+x2)+(x1+x3), (x0+x2)+(x1+x3)] */
    /* xmm1 lower double = the total sum */
    movq          %xmm1, 0(%r14, %rax, 8)  /* Wait, rax was modified? Let me check. */

    /* rax still holds i? Let me trace: rax = i at outer loop start.
       We used leaq 1(%rax), %rcx which doesn't modify rax.
       imulq %r15, %rax, %r10 uses rax but doesn't modify it.
       So rax still = i. Good.
    */
    /* But wait: %r14 + rax*8 for y[i] */
    movq          %xmm1, 0(%r14, %rax, 8)

    /* Next outer iteration */
    addq          $1, %rax
    jmp           .Louter

.Lend:
    popq          %r15
    popq          %r14
    popq          %r13
    popq          %r12
    popq          %rbx
    popq          %rbp
    ret

    .size trmv, .-trmv
