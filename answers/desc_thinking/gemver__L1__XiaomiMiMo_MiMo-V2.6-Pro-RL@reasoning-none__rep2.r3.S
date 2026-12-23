/* gemver: W = W + alpha*A*X ; X = X + Z ; X += beta*A'*Y ; A += U1*V1' + U2*V2'
   System V AMD64 ABI
   Args:
     rdi = long n
     xmm0 = double alpha
     xmm1 = double beta
     rsi  = double *A        (n x n, row-major)
     rdx  = const double *u1
     rcx  = const double *v1
     r8   = const double *u2
     r9   = const double *v2
     stack+8  = double *w
     stack+16 = double *x
     stack+24 = const double *y
     stack+32 = const double *z
*/

.globl gemver
.text
gemver:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* 6 * 8 = 48 bytes pushed; original stack args now at 48+8(rsp) = 56(%rsp) [w],
       64(%rsp)=x, 72(%rsp)=y, 80(%rsp)=z */

    /* Spill alpha and beta to stack */
    subq $32, %rsp
    /* args now at 80(%rsp)=w, 88(%rsp)=x, 96(%rsp)=y, 104(%rsp)=z */
    movsd %xmm0, 16(%rsp)        /* alpha */
    movsd %xmm1, 24(%rsp)        /* beta  */

    /* Move pointer args to long-lived registers */
    movq %rdi, %r15              /* r15 = n */
    movq %rsi, %r14              /* r14 = A  (base) */
    movq %rdx, %rbx              /* rbx = u1 */
    movq %rcx, %rbp              /* rbp = v1 */
    movq %r8,  %r12              /* r12 = u2 */
    movq %r9,  %r13              /* r13 = v2 */

    movq 80(%rsp), %rdi          /* rdi = w */
    movq 88(%rsp), %rsi          /* rsi = x */
    movq 96(%rsp), %rdx          /* rdx = y */
    movq 104(%rsp), %rcx         /* rcx = z */

    /* Save stack args in distinct regs that we DO NOT clobber inside loops */
    /* We'll use rsp+0 for w, rsp+8 for x, rsp+... but that's messy. Let's
       instead move them to r8, r9 which are currently free, and keep r10/r11
       as scratch. */
    movq %rdi, %r8               /* r8 = w  (long term) */
    movq %rsi, %r9               /* r9 = x  (long term) */
    /* y is in rdx, z is in rcx. Keep them as-is, they're free during part 1.
       Part 2 needs y, part 3 needs z, part 4 needs x. */

    /* We still need ripple for y and z. Save y, z into rsp slots */
    movq %rdx, (%rsp)            /* y */
    movq %rcx, 8(%rsp)           /* z */

    /* Now, permanent map for the whole function:
       r15 = n
       r14 = A base
       rbx = u1
       rbp = v1
       r12 = u2
       r13 = v2
       r8  = w
       r9  = x
       (%rsp)   = y
       8(%rsp)  = z
       16(%rsp) = alpha
       24(%rsp) = beta
       rax, rcx, r10, r11, rdx, rdi, rsi = free scratch
    */

    /* ---- Zero n check ---- */
    cmpq $0, %r15
    jle .Lretnil

/* ============================================================================
   PART 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
   Outer loop: i in rax (as counter)
   ========================================================================== */
    xorq %rax, %rax            /* i = 0 */
.Lp1_i:
    cmpq %r15, %rax
    jge .Lp2_begin

    /* Load u1[i], u2[i] */
    movsd (%rbx,%rax,8), %xmm8    /* u1[i] */
    movsd (%r12,%rax,8), %xmm9    /* u2[i] */
    /* Broadcast */
    unpcklpd %xmm8, %xmm8
    unpcklpd %xmm9, %xmm9
    vbroadcastsd %xmm8, %ymm8
    vbroadcastsd %xmm9, %ymm9

    /* rowptr = A + i*n*8 */
    imulq %r15, %rax
    leaq (%r14,%rax,8), %rdi      /* rdi = &A[i][0] */
    /* Recover i: rax = i*n -> i = rax / n ; too costly. Instead, save i first. */
    /* Approach: store i in r10 before imul; use rdx as row offset counter. */
    /* We already imul'ed. Let's instead just use a separate index variable. */
    /* CHANGE: use rdx as "row pointer" and keep i in rax separately. */
    /* But we lost the row offset. Reset: */
    divq %r15                 /* rax = i (quot), rdx = 0 (rem) */
    /* That only works because we multiplied exactly. */
    /* Now rax = i again, rdi = correct row pointer */
    /* However divq sets both rax and rdx. rdx becomes remainder(=0). Now we lost nothing. */

    /* rdi = row pointer; i in rax. j in r10. */
    movq %r15, %rcx               /* we'll compare against n */
    xorq %r10, %r10               /* j = 0 */

    /* Vectorized: 4 doubles at a time */
    subq $4, %rcx
    js .Lp1_j_scalar

.Lp1_j_vec:
    /* Load 4 doubles from v1 and v2 */
    movupd 0(%rbp,%r10,8), %xmm4   /* v1[j..j+1] */
    movupd 16(%rbp,%r10,8), %xmm6  /* v1[j+2..j+3] */
    movupd 0(%r13,%r10,8), %xmm5  /* v2[j..j+1] */
    movupd 16(%r13,%r10,8), %xmm7  /* v2[j+2..j+3] */

    /* We want 4-wide: better use ymm loads of 4 doubles. Try: */
    vmovupd 0(%rbp,%r10,8), %ymm4  /* v1[j..j+3] */
    vmovupd 0(%r13,%r10,8), %ymm5  /* v2[j..j+3] */
    vmulpd %ymm8, %ymm4, %ymm4    /* u1[i] * v1[j..] */
    vmulpd %ymm9, %ymm5, %ymm5    /* u2[i] * v2[j..] */
    vaddpd %ymm5, %ymm4, %ymm4
    vaddpd 0(%rdi,%r10,8), %ymm4, %ymm4   /* A[i][j..] += */
    vmovupd %ymm4, 0(%rdi,%r10,8)

    addq $4, %r10
    cmpq %r10, %rcx
    jge .Lp1_j_vec

    /* fall through to scalar cleanup (rcx = n-4; loop ended when j>n-4) */
.Lp1_j_scalar:
    /* Reset j = remaining count. Compute j = (r10). Loop to n */
.Lp1_js_loop:
    cmpq %r15, %r10
    jge .Lp1_i_next

    movsd 0(%rbp,%r10,8), %xmm0   /* v1[j] */
    movsd 0(%r13,%r10,8), %xmm1   /* v2[j] */
    movsd (%rbx,%rax,8), %xmm2    /* u1[i] -- reload (rax=i) */
    movsd (%r12,%rax,8), %xmm3    /* u2[i] */
    mulsd %xmm2, %xmm0
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    addsd 0(%rdi,%r10,8), %xmm0
    movsd %xmm0, 0(%rdi,%r10,8)

    incq %r10
    jmp .Lp1_js_loop

.Lp1_i_next:
    incq %rax
    jmp .Lp1_i

/* ============================================================================
   PART 2: x[i] += beta * sum_j A[j][i]*y[j]   (A column i)
   ==========================================================================*/
.Lp2_begin:
    /* Load beta once */
    movsd 24(%rsp), %xmm7
    unpcklpd %xmm7, %xmm7
    vbroadcastsd %xmm7, %ymm15    /* ymm15 = beta broadcast */

    movq (%rsp), %r10             /* r10 = y base */

    movq %r15, %rcx               /* rcx = n  (may be > array)  */
    xorq %rax, %rax               /* i = 0 */
.Lp2_i:
    cmpq %r15, %rax
    jge .Lp3_begin

    /* Compute sum_j A[j][i]*y[j] */
    /* A[j][i] = A_base + (j*n + i)*8 */
    /* We need stride = n elements between consecutive A[j][i] for j+1. */

    /* Vectorize: 4 j's at a time -> A[j*n+i] for j, j+1, j+2, j+3 */
    /* Gather needed since n is runtime. Use scalar but unrolled */

    /* Use 2 scalar accumulators */
    vpxor %ymm10, %ymm10, %ymm10   /* acc1 = 0 (doubles) */
    vpxor %ymm11, %ymm11, %ymm11   /* acc2 */

    xorq %r11, %r11               /* j = 0 */
    movq %r15, %rdi
    andq $-2, %rdi                /* round up? No, round down to multiple of 2 */

    cmpq $2, %rdi
    jl .Lp2_j_scalar

.Lp2_j_vec2:
    /* Load 2 y's and 2 A column-aligned values */
    /* But A is strided: A[j*n+i] and A[(j+1)*n+i] = A[j*n+i] + n*8 */
    /* Use scalar loads doubling */
    /* j: */
    movq %r11, %rsi
    imulq %r15, %rsi
    addq %rax, %rsi              /* rsi = j*n + i */
    movupd 0(%r14,%rsi,8), %xmm0  /* this is 2 doubles which span wrong stride */
    /* Actually the two doubles at [j*n+i] and [j*n+i+1] are TWO COLUMNS, not two j's. */
    /* So we need GATHER-like scalar loads. Fall back to scalar. */
    jmp .Lp2_j_scalar

.Lp2_j_scalar:
    /* j = 0; reset */
    xorq %r11, %r11

.Lp2_j_loop:
    cmpq %r15, %r11
    jge .Lp2_j_done

    /* index = j*n + i */
    movq %r11, %rsi
    imulq %r15, %rsi
    addq %rax, %rsi
    movsd 0(%r14,%rsi,8), %xmm0   /* A[j][i] */
    movsd 0(%r10,%r11,8), %xmm1   /* y[j] */
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm10
    incq %r11
    jmp .Lp2_j_loop

.Lp2_j_done:
    /* x[i] += beta * sum */
    movsd %xmm10, %xmm0
    mulsd 24(%rsp), %xmm0
    addsd 0(%r9,%rax,8), %xmm0
    movsd %xmm0, 0(%r9,%rax,8)

    incq %rax
    jmp .Lp2_i

/* ============================================================================
   PART 3: x[i] += z[i]
   ==========================================================================*/
.Lp3_begin:
    movq 8(%rsp), %r10      /* r10 = z base */
    xorq %rax, %rax
.Lp3_i:
    cmpq %r15, %rax
    jge .Lp4_begin

    /* Vectorize 4 at a time if possible */
    movq %r15, %rcx
    subq %rax, %rcx
    cmpq $4, %rcx
    jl .Lp3_scalar

    vmovupd (%r9,%rax,8), %ymm0
    vmovupd (%r10,%rax,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rax,8)
    addq $4, %rax
    jmp .Lp3_i

.Lp3_scalar:
    cmpq %r15, %rax
    jge .Lp4_begin
    movsd (%r9,%rax,8), %xmm0
    movsd (%r10,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r9,%rax,8)
    incq %rax
    jmp .Lp3_i

/* ============================================================================
   PART 4: w[i] += alpha * sum_j A[i][j]*x[j]
   ==========================================================================*/
.Lp4_begin:
    xorq %rax, %rax         /* i = 0 */

.Lp4_i:
    cmpq %r15, %rax
    jge .Lretnil

    /* rowptr = A + i*n*8 */
    movq %rax, %rsi
    imulq %r15, %rsi
    leaq (%r14,%rsi,8), %rdi   /* rdi = &A[i][0] */

    /* sum in xmm0 */
    vpxor %ymm0, %ymm0, %ymm0
    vpxor %ymm1, %ymm1, %ymm1

    xorq %r11, %r11           /* j = 0 */
    movq %r15, %rcx
    andq $-4, %rcx            /* multiple of 4 */

    cmpq $4, %rcx
    jl .Lp4_j_sc

.Lp4_j_vec:
    vmovupd 0(%rdi,%r11,8), %ymm2
    vmovupd 0(%r9,%r11,8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $4, %r11
    cmpq %r11, %rcx
    jg .Lp4_j_vec

.Lp4_j_sc:
    cmpq %r15, %r11
    jge .Lp4_j_done
    movsd 0(%rdi,%r11,8), %xmm2
    mulsd 0(%r9,%r11,8), %xmm2
    addsd %xmm2, %xmm1
    incq %r11
    jmp .Lp4_j_sc

.Lp4_j_done:
    /* sum = ymm0 (4 lanes) + xmm1 (scalar) */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vunpcklpd %xmm0, %xmm0, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    addsd %xmm1, %xmm0

    /* w[i] += alpha * sum */
    mulsd 16(%rsp), %xmm0
    addsd 0(%r8,%rax,8), %xmm0
    movsd %xmm0, 0(%r8,%rax,8)

    incq %rax
    jmp .Lp4_i

/* ============================================================================
   DONE
   ==========================================================================*/
.Lretnil:
    vzeroupper
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
