    .text
    .globl mm3
    .type mm3, @function

/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * System V: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
 *           stack: 16(%rbp)=A 24(%rbp)=B 32(%rbp)=F 40(%rbp)=C 48(%rbp)=D 56(%rbp)=G
 *
 * Each phase computes  OUT = LEFT * RIGHT  (LEFT is outer x mid,
 * RIGHT is mid x width, OUT is outer x width) as outer-product
 * accumulation over rows with k ascending, so every output element
 * accumulates in exactly the same order (same rounding steps) as the
 * reference C code.  Separate vmulpd/vaddpd (no FMA) for bit-exactness.
 *
 * Register roles inside a phase:
 *   rbx = output base, r12 = left base, r13 = right base
 *   r14 = i (outer), rcx = k (middle), rdx = block counter, rsi = tail counter
 *   r8  = address of left element broadcast for current k
 *   r9  = running pointer into right row (r10 = right row base)
 *   r11 = running pointer into output row
 *   ymm0 = broadcast scalar, ymm1 = product, ymm2 = 4-double block
 *   xmm0/xmm1 = scalar tail work registers
 *
 * NOTE: the broadcast of LEFT[i][k] must be vbroadcastsd from memory
 * (AVX1: VEX.256.F2.0F38.19, reads only 8 bytes, all four lanes equal).
 * vmovddup ymm, m256 would NOT work: it duplicates the low 64 bits of
 * each 128-bit lane, giving {m[0], m[0], m[4], m[4]} -- lanes 2 and 3
 * would multiply by LEFT[i][k+4] instead of LEFT[i][k].
 */
.macro PHASE OUT, LEFT, RIGHT, BOUTER, BMID, BW
    movq    \OUT, %rbx
    movq    \LEFT, %r12
    movq    \RIGHT, %r13
    xorl    %r14d, %r14d
.Louter\@:
    cmpq    \BOUTER, %r14
    jge     .Ldone\@
    /* r11 = output row base = rbx + i * 8*width */
    movq    \BW, %rax
    shlq    $3, %rax
    imulq   %r14, %rax
    leaq    (%rbx,%rax), %r11
    /* r8 = left row base = r12 + i * 8*mid */
    movq    \BMID, %rax
    shlq    $3, %rax
    imulq   %r14, %rax
    leaq    (%r12,%rax), %r8
    /* zero the output row: floor(width/4) full 32-byte blocks */
    vpxor   %xmm2, %xmm2, %xmm2
    movq    \BW, %rdx
    shrq    $2, %rdx
    jz      .Lzt\@
.Lzb\@:
    vmovupd %ymm2, (%r11)
    addq    $32, %r11
    decq    %rdx
    jnz     .Lzb\@
.Lzt\@:
    /* scalar zeroing of width mod 4 tail elements */
    movq    \BW, %rsi
    andq    $3, %rsi
    jz      .Lzend\@
.Lztl\@:
    vmovsd  %xmm2, (%r11)
    addq    $8, %r11
    decq    %rsi
    jnz     .Lztl\@
.Lzend\@:
    /* middle loop over k, ascending */
    xorl    %ecx, %ecx
.Lmid\@:
    cmpq    \BMID, %rcx
    jge     .Lmidend\@
    /* r10 = right row base = r13 + k * 8*width */
    movq    \BW, %rax
    shlq    $3, %rax
    imulq   %rcx, %rax
    leaq    (%r13,%rax), %r10
    /* r11 = output row base again (clobbered by inner loops each k) */
    movq    \BW, %rax
    shlq    $3, %rax
    imulq   %r14, %rax
    leaq    (%rbx,%rax), %r11
    /* broadcast left[i][k] into all four lanes of ymm0 */
    vbroadcastsd (%r8), %ymm0
    movq    %r10, %r9
    movq    \BW, %rdx
    shrq    $2, %rdx
    jz      .Lvt\@
.Lv\@:
    vmovupd (%r11), %ymm2
    vmulpd  (%r9), %ymm0, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r11)
    addq    $32, %r11
    addq    $32, %r9
    decq    %rdx
    jnz     .Lv\@
.Lvt\@:
    /* scalar tail: width mod 4 elements; scalar regs see low lane of ymm0 */
    movq    \BW, %rsi
    andq    $3, %rsi
    jz      .Lvend\@
.Lvtl\@:
    movsd   (%r9), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%r11), %xmm1
    movsd   %xmm1, (%r11)
    addq    $8, %r9
    addq    $8, %r11
    decq    %rsi
    jnz     .Lvtl\@
.Lvend\@:
    incq    %rcx
    addq    $8, %r8
    jmp     .Lmid\@
.Lmidend\@:
    incq    %r14
    jmp     .Louter\@
.Ldone\@:
.endm

/*
 * Frame layout:
 *   rbp          = saved caller rbp; 8(%rbp) = return address; 16..56(%rbp) = stack args
 *   rbp-8..rbp-40 = saved rbx, r12, r13, r14, r15   (five pushes)
 *   locals:      rbp-48 (nj), rbp-56 (ni), rbp-64 (nk), rbp-72 (nl), rbp-80 (nm),
 *                rbp-88 (E pointer)
 *   rsp is at rbp-128, well below all locals.
 */
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $88, %rsp            /* room for locals: rbp-48 .. rbp-88 */

    /* save sizes/pointers that live in registers we need to reuse */
    movq    %rsi, -48(%rbp)     /* nj */
    movq    %rdi, -56(%rbp)     /* ni */
    movq    %rdx, -64(%rbp)     /* nk */
    movq    %rcx, -72(%rbp)     /* nl */
    movq    %r8,  -80(%rbp)     /* nm */
    movq    %r9,  -88(%rbp)     /* E  */

    /* Phase 1: E (ni x nj) = A (ni x nk) * B (nk x nj) */
    PHASE   -88(%rbp), 16(%rbp), 24(%rbp), -56(%rbp), -64(%rbp), -48(%rbp)

    /* Phase 2: F (nj x nl) = C (nj x nm) * D (nm x nl) */
    PHASE   32(%rbp), 40(%rbp), 48(%rbp), -48(%rbp), -80(%rbp), -72(%rbp)

    /* Phase 3: G (ni x nl) = E (ni x nj) * F (nj x nl) */
    PHASE   56(%rbp), -88(%rbp), 32(%rbp), -56(%rbp), -48(%rbp), -72(%rbp)

    vzeroupper
    addq    $88, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
