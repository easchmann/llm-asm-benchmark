/* mm3.S -- G = (A*B) * (C*D) for the System V x86-64 ABI (GNU as, AT&T syntax).
 *
 * E (ni x nj) receives A*B; F (nj x nl) receives C*D; G (ni x nl) = E*F.
 * Each product is computed with an i-k-j loop order: for every destination
 * row, successive "scalar * source row" updates are accumulated with AVX
 * (VEX-encoded, 4 doubles per iteration, scalar tail).  Nothing is called;
 * all kernels are inlined through macros.  Only SSE2-class/AVX/AVX2-legal
 * instructions are emitted (no AVX-512, no FMA3).
 *
 * Clobbers/callee-saved usage: rbx, r12-r15 saved/restored.
 * Stack args (5th+): A=16(%rbp) B=24(%rbp) F=32(%rbp) C=40(%rbp)
 *                    D=48(%rbp) G=56(%rbp)
 */

        .text
        .globl  mm3
        .type   mm3, @function
        .p2align 4

/* ZERO_MAT ptr, cnt : store 0.0 over cnt doubles at (%\ptr).
 * Clobbers: rax, r10, r11, xmm3/ymm3, xmm4. Preserves ptr and cnt regs. */
.macro ZERO_MAT ptr, cnt
        movq    %\ptr, %r10
        leaq    (%\ptr,%\cnt,8), %r11          /* one past end (bytes)  */
        leaq    -32(%r11), %rax                /* last safe 32B start   */
        vxorps  %ymm3, %ymm3, %ymm3
        vxorps  %xmm4, %xmm4, %xmm4
.Lz0\@:
        cmpq    %rax, %r10
        ja      .Lz1\@
        vmovups %ymm3, (%r10)
        addq    $32, %r10
        jmp     .Lz0\@
.Lz1\@:
        cmpq    %r11, %r10
        jae     .Lz2\@
        vmovsd  %xmm4, (%r10)
        addq    $8, %r10
        jmp     .Lz1\@
.Lz2\@:
.endm

/* AXPY dst, src, len : dst[0..len-1] += xmm0_scalar * src[0..len-1].
 * Clobbers: rax, r11, xmm0/ymm0, xmm1/ymm1, ymm2-unused. */
.macro AXPY dst, src, len
        vbroadcastsd %xmm0, %ymm0
        movq    %\len, %r11                     /* remaining doubles     */
        xorl    %eax, %eax                      /* element offset        */
.La0\@:
        cmpq    $4, %r11
        jb      .La1\@
        vmovups (%\src,%rax,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%\dst,%rax,8), %ymm1, %ymm1
        vmovups %ymm1, (%\dst,%rax,8)
        addq    $4, %rax
        subq    $4, %r11
        jmp     .La0\@
.La1\@:
        testq   %r11, %r11
        jz      .La2\@
        vmovsd  (%\src,%rax,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%\dst,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%\dst,%rax,8)
        incq    %rax
        decq    %r11
        jmp     .La1\@
.La2\@:
.endm

mm3:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        /* Persistent values: rbx=ni r12=nj r13=nl r14=nm r15=E, rdi=nk */
        mov     %rdi, %rbx                      /* ni                    */
        mov     %rsi, %r12                      /* nj                    */
        mov     %rcx, %r13                      /* nl                    */
        mov     %r8,  %r14                      /* nm                    */
        mov     %r9,  %r15                      /* E                     */
        mov     %rdx, %rdi                      /* nk (phase-1 bound)    */

/* ---------------- Phase 1: E(i,j) = sum_k A(i,k)*B(k,j) ---------------- */
        mov     %rbx, %rax
        imul    %r12, %rax                      /* ni*nj                 */
        ZERO_MAT r15, rax
        mov     16(%rbp), %r9                   /* A                     */
        mov     24(%rbp), %r8                   /* B                     */
        xor     %ecx, %ecx                      /* i                     */
.Lp1i:
        mov     %rcx, %rax
        imul    %r12, %rax
        lea     (%r15,%rax,8), %r10             /* E row i               */
        xor     %edx, %edx                      /* k                     */
.Lp1k:
        mov     %rcx, %rax
        imul    %rdi, %rax
        add     %rdx, %rax
        vmovsd  (%r9,%rax,8), %xmm0             /* A[i][k]               */
        mov     %rdx, %rax
        imul    %r12, %rax
        lea     (%r8,%rax,8), %r11              /* B row k               */
        AXPY    r10, r11, r12                   /* E row i += a * B row k */
        inc     %rdx
        cmp     %rdi, %rdx
        jb      .Lp1k
        inc     %rcx
        cmp     %rbx, %rcx
        jb      .Lp1i

/* ---------------- Phase 2: F(j,l) = sum_m C(j,m)*D(m,l) ---------------- */
        mov     32(%rbp), %r9                   /* F                     */
        mov     %r12, %rax
        imul    %r13, %rax                      /* nj*nl                 */
        ZERO_MAT r9, rax
        mov     48(%rbp), %r8                   /* D                     */
        mov     40(%rbp), %rdi                  /* C                     */
        xor     %ecx, %ecx                      /* j                     */
.Lp2j:
        mov     %rcx, %rax
        imul    %r13, %rax
        lea     (%r9,%rax,8), %r10              /* F row j               */
        xor     %edx, %edx                      /* m                     */
.Lp2m:
        mov     %rdx, %rax
        imul    %r13, %rax
        lea     (%r8,%rax,8), %r11              /* D row m               */
        mov     %rcx, %rax
        imul    %r14, %rax
        add     %rdx, %rax
        vmovsd  (%rdi,%rax,8), %xmm0            /* C[j][m]               */
        AXPY    r10, r11, r13                   /* F row j += c * D row m */
        inc     %rdx
        cmp     %r14, %rdx
        jb      .Lp2m
        inc     %rcx
        cmp     %r12, %rcx
        jb      .Lp2j

/* ---------------- Phase 3: G(i,l) = sum_j E(i,j)*F(j,l) ---------------- */
        mov     56(%rbp), %r8                   /* G                     */
        mov     %rbx, %rax
        imul    %r13, %rax                      /* ni*nl                 */
        ZERO_MAT r8, rax
        xor     %ecx, %ecx                      /* i                     */
.Lp3i:
        mov     %rcx, %rax
        imul    %r13, %rax
        lea     (%r8,%rax,8), %r10              /* G row i               */
        xor     %edx, %edx                      /* j                     */
.Lp3j:
        mov     %rdx, %rax
        imul    %r13, %rax
        lea     (%r9,%rax,8), %r11              /* F row j               */
        mov     %rcx, %rax
        imul    %r12, %rax
        add     %rdx, %rax
        vmovsd  (%r15,%rax,8), %xmm0            /* E[i][j]               */
        AXPY    r10, r11, r13                   /* G row i += e * F row j */
        inc     %rdx
        cmp     %r12, %rdx
        jb      .Lp3j
        inc     %rcx
        cmp     %rbx, %rcx
        jb      .Lp3i

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   mm3, .-mm3
        .section .note.GNU-stack,"",@progbits
