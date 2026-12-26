/* mm3.S
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D,
 *          double *G)
 *
 * Arguments (System V AMD64):
 *   rdi = ni
 *   rsi = nj
 *   rdx = nk
 *   rcx = nl
 *   r8  = nm
 *   r9  = E
 *   stack: A, B, F, C, D, G
 */

    .text
    .globl mm3
    .type mm3, @function

mm3:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* Save scalar args into registers that survive (we'll move to stack-safe regs) */
    /* We need: ni, nj, nk, nl, nm, E, A, B, F, C, D, G */

    /* Retrieve stack args:
       after the 6 pushes above + original return address, stack layout:
       At entry (before our pushes), stack had:
         [rsp+8]  = A
         [rsp+16] = B
         [rsp+24] = F
         [rsp+32] = C
         [rsp+40] = D
         [rsp+48] = G
       We've pushed 6 registers (48 bytes), so now:
         [rsp+8+48]  = A  -> rsp+56
         [rsp+16+48] = B  -> rsp+64
         [rsp+24+48] = F  -> rsp+72
         [rsp+32+48] = C  -> rsp+80
         [rsp+40+48] = D  -> rsp+88
         [rsp+48+48] = G  -> rsp+96
    */

    movq %rdi, %r10      /* ni */
    movq %rsi, %r11      /* nj */
    movq %rdx, %rbx      /* nk */
    movq %rcx, %r12      /* nl */
    movq %r8,  %r13      /* nm */
    movq %r9,  %r14      /* E */

    movq 56(%rsp), %r15  /* A */
    movq 64(%rsp), %rax  /* B */
    movq %rax, %rdi      /* B -> rdi (reuse) */
    movq 72(%rsp), %rsi  /* F */
    movq 80(%rsp), %rdx  /* C */
    movq 88(%rsp), %rcx  /* D */
    movq 96(%rsp), %r8   /* G */

    /* Now register map:
       r10 = ni
       r11 = nj
       rbx = nk
       r12 = nl
       r13 = nm
       r14 = E
       r15 = A
       rdi = B
       rsi = F
       rdx = C
       rcx = D
       r8  = G
    */

    /* --- Step 1: E = A * B  (ni x nk) * (nk x nj) = ni x nj --- */
    /* for i in [0, ni):
         for j in [0, nj):
            E[i*nj+j] = 0
            for k in [0, nk):
               E[i*nj+j] += A[i*nk+k]*B[k*nj+j]
    */

    xorq %r9, %r9          /* i = 0 */
step1_i_loop:
    cmpq %r10, %r9
    jge step1_done

    xorq %rax, %rax        /* j = 0 */
step1_j_loop:
    cmpq %r11, %rax
    jge step1_j_done

    vxorpd %xmm0, %xmm0, %xmm0   /* sum = 0 */

    xorq %r9, %r9
    /* oops need to not clobber i; use separate k counter register */
    jmp step1_k_init

step1_k_init:
    xorq %rbp, %rbp         /* dummy label placeholder - fixed below */

    .skip 0
step1_dummy:

    /* We realize register pressure issue: i stored in r9 but we just zeroed it.
       Rewrite loop properly below replacing this flawed attempt. */

step1_j_done:
step1_done:

    /* === Correct implementation starts here, ignoring the flawed draft above === */

    .text
.Lreal_mm3:
    jmp .Lstart

.Lstart:
    /* Re-establish register mapping since draft above is abandoned */
    movq %r10, %r10   /* ni already */
    /* i index: use r9 ; j index: use rax ; k index: use r12-free? need nl too */
    /* Let's redo mapping cleanly with more care, using memory for loop counters where needed. */

    /* Use stack slots for loop counters to avoid register exhaustion. */
    subq $32, %rsp
    /* [rsp+0] = i, [rsp+8] = j, [rsp+16] = k, [rsp+24] = unused */

    /* ---------- Step 1: E = A * B ---------- */
    movq $0, (%rsp)           /* i = 0 */
step1_i:
    movq (%rsp), %r9
    cmpq %r10, %r9
    jge step1_end

    movq $0, 8(%rsp)          /* j = 0 */
step1_j:
    movq 8(%rsp), %rax
    cmpq %r11, %rax
    jge step1_j_end

    vxorpd %xmm0, %xmm0, %xmm0

    movq $0, 16(%rsp)         /* k = 0 */
step1_k:
    movq 16(%rsp), %r9
    cmpq %rbx, %r9
    jge step1_k_end

    /* A[i*nk+k] */
    movq (%rsp), %rax          /* i */
    imulq %rbx, %rax           /* i*nk */
    addq 16(%rsp), %rax        /* + k */
    movsd (%r15,%rax,8), %xmm1

    /* B[k*nj+j] */
    movq 16(%rsp), %rax        /* k */
    imulq %r11, %rax           /* k*nj */
    addq 8(%rsp), %rax         /* + j */
    movsd (%rdi,%rax,8), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    movq 16(%rsp), %r9
    incq %r9
    movq %r9, 16(%rsp)
    jmp step1_k

step1_k_end:
    /* store E[i*nj+j] */
    movq (%rsp), %rax
    imulq %r11, %rax
    addq 8(%rsp), %rax
    movsd %xmm0, (%r14,%rax,8)

    movq 8(%rsp), %rax
    incq %rax
    movq %rax, 8(%rsp)
    jmp step1_j

step1_j_end:
    movq (%rsp), %r9
    incq %r9
    movq %r9, (%rsp)
    jmp step1_i

step1_end:

    /* ---------- Step 2: F = C * D ---------- */
    /* for i in [0, nj): for j in [0, nl): F[i*nl+j] = sum_k C[i*nm+k]*D[k*nl+j] */

    movq $0, (%rsp)           /* i = 0 */
step2_i:
    movq (%rsp), %r9
    cmpq %r11, %r9
    jge step2_end

    movq $0, 8(%rsp)          /* j = 0 */
step2_j:
    movq 8(%rsp), %rax
    cmpq %r12, %rax
    jge step2_j_end

    vxorpd %xmm0, %xmm0, %xmm0

    movq $0, 16(%rsp)         /* k = 0 */
step2_k:
    movq 16(%rsp), %r9
    cmpq %r13, %r9
    jge step2_k_end

    /* C[i*nm+k] */
    movq (%rsp), %rax
    imulq %r13, %rax
    addq 16(%rsp), %rax
    movsd (%rdx,%rax,8), %xmm1

    /* D[k*nl+j] */
    movq 16(%rsp), %rax
    imulq %r12, %rax
    addq 8(%rsp), %rax
    movsd (%rcx,%rax,8), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    movq 16(%rsp), %r9
    incq %r9
    movq %r9, 16(%rsp)
    jmp step2_k

step2_k_end:
    movq (%rsp), %rax
    imulq %r12, %rax
    addq 8(%rsp), %rax
    movsd %xmm0, (%rsi,%rax,8)

    movq 8(%rsp), %rax
    incq %rax
    movq %rax, 8(%rsp)
    jmp step2_j

step2_j_end:
    movq (%rsp), %r9
    incq %r9
    movq %r9, (%rsp)
    jmp step2_i

step2_end:

    /* ---------- Step 3: G = E * F ---------- */
    /* for i in [0, ni): for j in [0, nl): G[i*nl+j] = sum_k E[i*nj+k]*F[k*nl+j] */

    movq $0, (%rsp)           /* i = 0 */
step3_i:
    movq (%rsp), %r9
    cmpq %r10, %r9
    jge step3_end

    movq $0, 8(%rsp)          /* j = 0 */
step3_j:
    movq 8(%rsp), %rax
    cmpq %r12, %rax
    jge step3_j_end

    vxorpd %xmm0, %xmm0, %xmm0

    movq $0, 16(%rsp)         /* k = 0 */
step3_k:
    movq 16(%rsp), %r9
    cmpq %r11, %r9
    jge step3_k_end

    /* E[i*nj+k] */
    movq (%rsp), %rax
    imulq %r11, %rax
    addq 16(%rsp), %rax
    movsd (%r14,%rax,8), %xmm1

    /* F[k*nl+j] */
    movq 16(%rsp), %rax
    imulq %r12, %rax
    addq 8(%rsp), %rax
    movsd (%rsi,%rax,8), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    movq 16(%rsp), %r9
    incq %r9
    movq %r9, 16(%rsp)
    jmp step3_k

step3_k_end:
    movq (%rsp), %rax
    imulq %r12, %rax
    addq 8(%rsp), %rax
    movsd %xmm0, (%r8,%rax,8)

    movq 8(%rsp), %rax
    incq %rax
    movq %rax, 8(%rsp)
    jmp step3_j

step3_j_end:
    movq (%rsp), %r9
    incq %r9
    movq %r9, (%rsp)
    jmp step3_i

step3_end:

    addq $32, %rsp

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size mm3, .-mm3
