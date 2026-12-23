/* atax.S — x86-64 AT&T syntax, GNU assembler */
.globl atax

.text

atax:
    /* System V: m in rdi, n in rsi, A in rdx, x in rcx, y in r8, tmp in r9 */
    pushq   %rbx               /* save callee-saved reg (we'll use rbx for row stride) */

    /* Compute n*8 = row stride in bytes, store in rbx */
    movq    %rsi, %rbx
    shlq    $3, %rbx           /* rbx = 8*n */

    /* r11 = n & -4 (largest multiple of 4 <= n) */
    movq    %rsi, %r11
    andq    $-4, %r11          /* r11 = floor(n/4)*4 */

    /* ---- Clear y[0..n-1] ---- */
    xorl    %eax, %eax         /* eax = 0 */
    /* Vector part: clear 4 at a time */
    xorl    %ecx, %ecx         /* j = 0 */
1:
    cmpq    %r11, %rcx
    jge     2f
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rcx,8)
    addq    $4, %rcx
    jmp     1b
2:
    /* Scalar part */
    cmpq    %rsi, %rcx
    jge     3f
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rcx,8)
    incq    %rcx
    jmp     2b
3:
    /* ---- Main loop over rows ---- */
    /* rdi = m (row counter), rdx = A pointer, r9 = tmp pointer */
    movq    %rdi, %rax         /* save m in rax for outer loop */
    movq    %rsi, %rdi         /* save n in rdi? no — keep rdi as counter but we need rsi too */
    /* We'll reuse rdi as row counter, rsi as n, but we need to preserve n for loops */
    movq    %rsi, %r12         /* save n in r12 (callee-saved) */
    movq    %rax, %rdi         /* rdi = m */

4:  /* top of row loop */
    testq   %rdi, %rdi
    jle     6f                 /* if m <= 0 skip */

    /* ---- Compute tmp[i] = sum_j A[i][j] * x[j] ---- */
    vxorpd  %ymm4, %ymm4, %ymm4   /* accumulator for vector part */
    xorl    %ecx, %ecx            /* j = 0 */

    /* Vector part */
5:
    cmpq    %r11, %rcx
    jge     7f
    vmovupd (%rdx,%rcx,8), %ymm0
    vmovupd (%rdx? no: need x pointer */ 
    /* wait: x is in rcx originally but we clobbered rcx; need to save x pointer */
    /* Fix: move original args to callee-saved regs early */
    /* Let's redo register allocation: */
    /* rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp */
    /* We'll save x in r13, y in r14, and use r15 for row stride */

    /* Because we already clobbered some, let's restart properly at start */

    /* ====== FIXED IMPLEMENTATION ====== */
    /* The above was flawed; redo from scratch */

    /* Since the plan assumed only caller-saved regs but we now need several callee-saved,
       we'll push them at entry. */

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* args: m=rdi, n=rsi, A=rdx, x=rcx, y=r8, tmp=r9 */

    /* Save arguments */
    movq    %rdi, %r12        /* r12 = m */
    movq    %rsi, %r13        /* r13 = n */
    movq    %rdx, %r14        /* r14 = A */
    movq    %rcx, %r15        /* r15 = x */
    /* y is in r8, tmp in r9 — we'll keep them there, but r8/r9 are caller-saved and we might use them later, so save them too? We'll keep them since we won't clobber them without care. */

    /* row stride = 8*n in rbx */
    movq    %r13, %rbx
    shlq    $3, %rbx

    /* r11 = n & -4 */
    movq    %r13, %r11
    andq    $-4, %r11

    /* ---- Clear y ---- */
    xorl    %eax, %eax
    xorl    %edi, %edi        /* j = 0 */
10:
    cmpq    %r11, %rdi
    jge     11f
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rdi,8)
    addq    $4, %rdi
    jmp     10b
11:
    cmpq    %r13, %rdi
    jge     12f
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rdi,8)
    incq    %rdi
    jmp     11b
12:

    /* ---- Main row loop ---- */
    movq    %r12, %rdi        /* i = m */
    movq    %r14, %rdx        /* Aptr = A */
    movq    %r9, %r10         /* tmpPtr = tmp */

20:
    testq   %rdi, %rdi
    jle     30f

    /* dot product: tmp[i] = sum_j A[i][j]*x[j] */
    vxorpd  %ymm4, %ymm4, %ymm4   /* accumulator for 4 lanes */
    xorl    %ecx, %ecx        /* j = 0 */

21:
    cmpq    %r11, %rcx
    jge     22f
    vmovupd (%rdx,%rcx,8), %ymm0       /* A[i][j..j+3] */
    vmovupd (%r15,%rcx,8), %ymm1       /* x[j..j+3] */
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    addq    $4, %rcx
    jmp     21b

22:
    /* horizontal add ymm4 -> scalar in xmm0 */
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0   /* scalar sum now in xmm0 */

    /* scalar tail */
    cmpq    %r13, %rcx
    jge     23f
    vmovsd  (%rdx,%rcx,8), %xmm1
    vmovsd  (%r15,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     22b

23:
    /* store to tmp[i] */
    vmovsd  %xmm0, (%r10)
    /* broadcast scalar to all lanes */
    vbroadcastsd %xmm0, %ymm4   /* ymm4 = s, s, s, s */

    /* update y[j] += A[i][j] * s */
    xorl    %ecx, %ecx        /* j=0 */

24:
    cmpq    %r11, %rcx
    jge     25f
    vmovupd (%rdx,%rcx,8), %ymm0       /* A[i][j..j+3] */
    vmulpd  %ymm4, %ymm0, %ymm0        /* * s */
    vmovupd (%r8,%rcx,8), %ymm1        /* y[j..j+3] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rcx,8)
    addq    $4, %rcx
    jmp     24b

25:
    cmpq    %r13, %rcx
    jge     26f
    vmovsd  (%rdx,%rcx,8), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  (%r8,%rcx,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rcx,8)
    incq    %rcx
    jmp     25b

26:
    /* advance pointers */
    addq    %rbx, %rdx        /* A += 8*n */
    addq    $8, %r10          /* tmp++ */
    decq    %rdi              /* i-- */
    jmp     20b

30:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
